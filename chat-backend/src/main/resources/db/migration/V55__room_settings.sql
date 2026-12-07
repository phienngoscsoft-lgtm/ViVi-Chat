-- Feature 029 — Cấu hình quyền & hiển thị của nhóm.
--
-- Bảng riêng thay vì 7 cột trên `conversations` (research.md QĐ-A): `conversations`
-- dùng chung cho cả DM lẫn nhóm và nằm trên mọi truy vấn danh sách hội thoại —
-- thêm 7 cột boolean vào đó bắt mọi DM mang theo dữ liệu không bao giờ dùng tới.
-- Bảng riêng cũng dễ gỡ: bỏ tính năng chỉ cần drop một bảng.
--
-- Số hiệu V55 chứ không phải V49 như plan.md ghi — V49..V54 đã bị các feature
-- 030/031 chiếm trong lúc 029 nằm chờ.
CREATE TABLE room_settings (
    conversation_id             varchar(40) PRIMARY KEY
        REFERENCES conversations(id) ON DELETE CASCADE,
    -- Mặc định phải TÁI TẠO ĐÚNG hành vi đang chạy (FR-002). Đổi tên/ảnh nhóm
    -- hôm nay là việc chỉ quản trị viên làm được → cờ tương ứng TẮT. Sáu cờ còn
    -- lại phản ánh trạng thái nới lỏng hiện có → BẬT.
    allow_member_edit_profile   boolean     NOT NULL DEFAULT false,
    allow_member_pin            boolean     NOT NULL DEFAULT true,
    allow_member_create_note    boolean     NOT NULL DEFAULT true,
    allow_member_create_poll    boolean     NOT NULL DEFAULT true,
    allow_member_send_message   boolean     NOT NULL DEFAULT true,
    highlight_admin_messages    boolean     NOT NULL DEFAULT true,
    allow_new_member_read_history boolean   NOT NULL DEFAULT true,
    updated_at                  timestamptz NOT NULL DEFAULT now(),
    -- Không dùng cho tính năng nào ở đợt này. Giữ vì QĐ-1 của spec chấp nhận rủi
    -- ro "phó nhóm siết quyền mà trưởng nhóm không hay" — khi có tranh chấp, đây
    -- là thứ duy nhất trả lời được ai đã đổi.
    updated_by                  varchar(40)
);

-- PK trên conversation_id là đủ: mọi truy vấn đều theo khoá chính.

-- Backfill: mọi cột lấy DEFAULT, tức tái tạo đúng hành vi hiện tại.
-- ON CONFLICT DO NOTHING để migration chạy lại được mà không hỏng.
--
-- Backfill này KHÔNG bắt buộc phải đủ — đường đọc trả bộ mặc định khi thiếu hàng
-- (research.md QĐ-B). Nó chỉ để trạng thái CSDL nhất quán và tra cứu bằng SQL
-- cho ra kết quả đúng.
INSERT INTO room_settings (conversation_id)
SELECT id FROM conversations WHERE type = 'room'
ON CONFLICT (conversation_id) DO NOTHING;

COMMENT ON TABLE room_settings IS
    'Feature 029 — 7 cờ quyền/hiển thị của một nhóm; thiếu hàng nghĩa là dùng mặc định';
COMMENT ON COLUMN room_settings.allow_member_edit_profile IS
    'Mặc định false — giữ đúng hành vi "chỉ quản trị viên đổi tên/ảnh nhóm" đang chạy';
COMMENT ON COLUMN room_settings.highlight_admin_messages IS
    'Chỉ đổi hiển thị ở client; server luôn trả senderRole bất kể giá trị cờ (QĐ-D)';
