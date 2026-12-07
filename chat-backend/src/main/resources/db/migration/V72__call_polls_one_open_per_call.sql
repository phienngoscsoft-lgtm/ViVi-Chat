-- V72 — Feature 022 R6 "mỗi cuộc gọi tối đa một bình chọn đang mở" thành ràng buộc DB.
--
-- CallPollService kiểm "đang có poll mở chưa" rồi mới chèn. Host bấm đúp "Tạo" thì
-- hai lượt cùng qua bước kiểm và cuộc gọi có hai poll mở; activePoll trả về cái nào
-- là ngẫu nhiên (rà soát DB 2026-09-26). Index này chặn lượt sau, service đổi lỗi
-- thành 409 POLL_ALREADY_OPEN như khi tạo tuần tự.

-- Dữ liệu đã lỡ vi phạm: giữ poll mở mới nhất (ULID tăng theo thời gian), đóng
-- các poll còn lại để index dựng được.
UPDATE call_polls older
SET closed = true,
    closed_at = coalesce(older.closed_at, now())
WHERE NOT older.closed
  AND EXISTS (SELECT 1 FROM call_polls newer
              WHERE newer.call_id = older.call_id
                AND NOT newer.closed
                AND newer.id > older.id);

CREATE UNIQUE INDEX uq_call_polls_one_open_per_call ON call_polls (call_id) WHERE NOT closed;
