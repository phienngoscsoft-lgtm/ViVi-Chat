-- V60 — Ngưỡng autovacuum riêng cho các bảng ghi nóng.
--
-- Vì sao cần: mặc định của Postgres chỉ dọn khi số dòng chết đạt 20% số dòng sống
-- (autovacuum_vacuum_scale_factor = 0.2). Ngưỡng theo TỈ LỆ đó sai kiểu với hai nhóm
-- bảng ở đây:
--
--   1. Bảng hàng đợi (outbox_events, background_tasks): số dòng sống luôn gần 0 vì
--      job GC dọn sạch mỗi đêm, nên 20% của "gần 0" khiến autovacuum chạy liên tục
--      nhưng mỗi lần lại phải quét toàn bộ index — trong khi vòng đời thật của một
--      dòng là INSERT → UPDATE trạng thái → DELETE, tức mỗi dòng sinh ít nhất 2 phiên
--      bản chết. Đây là bảng bloat trước tiên trong mọi hệ Postgres có outbox.
--   2. Bảng nhỏ nhưng UPDATE dày (conversations mỗi tin nhắn, conversation_members
--      mỗi lần đọc, device_tokens mỗi lần mở app): 20% của vài trăm dòng là vài chục
--      dòng chết — nghe thì sớm, nhưng các bảng này bị UPDATE hàng nghìn lần mỗi giờ
--      nên vẫn phình nhanh hơn nhịp dọn mặc định.
--
-- Triệu chứng khi thiếu tuning này không phải lỗi mà là "app chậm dần không rõ lý do":
-- index phình khiến mỗi lần mở hội thoại đọc thêm page, và thống kê cũ khiến planner
-- chọn sai kế hoạch.
--
-- LƯU Ý cho người sửa sau: reloptions KHÔNG kế thừa từ bảng cha phân vùng xuống
-- partition con. Partition tháng mới do MessagePartitionScheduler tạo phải tự áp lại
-- cùng bộ tham số này — xem MessagePartitionScheduler.PARTITION_AUTOVACUUM_OPTIONS.

-- 1. Bảng hàng đợi — dọn theo SỐ LƯỢNG tuyệt đối, không theo tỉ lệ.
--    scale_factor = 0 tắt hẳn phần tỉ lệ: cứ 500 dòng chết là dọn, bảng to hay nhỏ
--    cũng vậy. cost_delay = 0 cho vacuum chạy hết tốc — hai bảng này luôn nhỏ nên
--    một lượt dọn chỉ tính bằng mili giây, không đáng phải nhường nhịn.
ALTER TABLE outbox_events SET (
    autovacuum_vacuum_scale_factor = 0,
    autovacuum_vacuum_threshold = 500,
    autovacuum_analyze_scale_factor = 0,
    autovacuum_analyze_threshold = 500,
    autovacuum_vacuum_cost_delay = 0
);

ALTER TABLE background_tasks SET (
    autovacuum_vacuum_scale_factor = 0,
    autovacuum_vacuum_threshold = 500,
    autovacuum_analyze_scale_factor = 0,
    autovacuum_analyze_threshold = 500,
    autovacuum_vacuum_cost_delay = 0
);

-- 2. Bảng nhỏ bị UPDATE dày — hạ tỉ lệ từ 0.2 xuống 0.05 (dọn sớm gấp 4 lần).
ALTER TABLE conversations SET (
    autovacuum_vacuum_scale_factor = 0.05,
    autovacuum_vacuum_threshold = 200,
    autovacuum_analyze_scale_factor = 0.05
);

ALTER TABLE conversation_members SET (
    autovacuum_vacuum_scale_factor = 0.05,
    autovacuum_vacuum_threshold = 200,
    autovacuum_analyze_scale_factor = 0.05
);

ALTER TABLE device_tokens SET (
    autovacuum_vacuum_scale_factor = 0.05,
    autovacuum_vacuum_threshold = 200,
    autovacuum_analyze_scale_factor = 0.05
);

ALTER TABLE refresh_tokens SET (
    autovacuum_vacuum_scale_factor = 0.05,
    autovacuum_vacuum_threshold = 200,
    autovacuum_analyze_scale_factor = 0.05
);

-- 3. Bảng phụ trợ của tin nhắn — chỉ INSERT/DELETE (thả reaction rồi gỡ, ẩn rồi hoàn
--    tác), tăng một chiều theo lượng tin nhắn. Nới hơn nhóm 2 vì tần suất ghi thấp
--    hơn nhiều, nhưng vẫn sớm gấp đôi mặc định.
ALTER TABLE message_reactions SET (
    autovacuum_vacuum_scale_factor = 0.1,
    autovacuum_vacuum_threshold = 500,
    autovacuum_analyze_scale_factor = 0.05
);

ALTER TABLE user_message_hidden SET (
    autovacuum_vacuum_scale_factor = 0.1,
    autovacuum_vacuum_threshold = 500,
    autovacuum_analyze_scale_factor = 0.05
);

ALTER TABLE message_bookmarks SET (
    autovacuum_vacuum_scale_factor = 0.1,
    autovacuum_vacuum_threshold = 500,
    autovacuum_analyze_scale_factor = 0.05
);

-- 4. Mọi partition hiện có của messages.
--
--    Partition tin nhắn gần như chỉ INSERT, nên thứ quan trọng không phải dọn dòng
--    chết mà là hai việc khác: (a) ANALYZE sớm để planner biết partition tháng này đã
--    có bao nhiêu dòng — thống kê rỗng làm nó chọn sai kế hoạch cho chính partition
--    nóng nhất; (b) VACUUM theo ngưỡng INSERT để visibility map được đánh dấu, nếu
--    không thì index-only scan của phân trang keyset phải chạm heap từng dòng.
--
--    Duyệt qua pg_inherits thay vì liệt kê tên: danh sách partition thay đổi hàng
--    tháng, còn migration thì đứng yên.
DO $$
DECLARE
    partition_name text;
BEGIN
    FOR partition_name IN
        SELECT child.relname
        FROM pg_inherits
        JOIN pg_class child ON child.oid = pg_inherits.inhrelid
        JOIN pg_class parent ON parent.oid = pg_inherits.inhparent
        WHERE parent.relname = 'messages'
    LOOP
        EXECUTE format(
            'ALTER TABLE %I SET ('
            || 'autovacuum_analyze_scale_factor = 0.02, '
            || 'autovacuum_analyze_threshold = 1000, '
            || 'autovacuum_vacuum_insert_scale_factor = 0.05, '
            || 'autovacuum_vacuum_insert_threshold = 1000)',
            partition_name
        );
    END LOOP;
END $$;

-- 5. Làm tươi thống kê ngay một lần. Ngưỡng ở trên chỉ có tác dụng cho lần ghi TIẾP
--    THEO; nếu thống kê hiện tại đã cũ thì hệ vẫn chạy với kế hoạch xấu cho tới khi
--    đủ lượng ghi kích hoạt autovacuum.
ANALYZE outbox_events;
ANALYZE background_tasks;
ANALYZE conversations;
ANALYZE conversation_members;
ANALYZE messages;
