-- Đồng bộ tên hiển thị: khi user đổi `users.display_name`, mọi bản sao đã
-- denormalized phải được làm mới thay vì đóng băng tên cũ.
--
-- Hai bản sao cần đánh dấu nguồn gốc để biết cái nào được phép ghi đè:
--   1. `conversations.name` của nhóm chưa đặt tên — ghép từ tên thành viên.
--   2. `messages.reply_to_sender_name` — tên người gửi tin gốc trong trích dẫn.

-- Nhóm đặt tên tay KHÔNG bao giờ bị ghi đè; chỉ nhóm tự sinh tên mới recompute.
-- Mặc định false: nhóm cũ không phân biệt được từng auto hay đặt tay, nên coi
-- như đặt tay — an toàn theo mặc định, đổi tên không đụng vào tên nhóm cũ.
ALTER TABLE conversations
    ADD COLUMN name_is_auto boolean NOT NULL DEFAULT false;

-- Trích dẫn lưu thêm id người gửi tin gốc để tìm ngược được khi tên đổi.
-- Cột `reply_to_sender_name` vẫn giữ: nó là đường đọc (tránh N+1 khi tải lịch
-- sử), cột này chỉ là khoá để cập nhật hàng loạt.
ALTER TABLE messages
    ADD COLUMN reply_to_sender_id varchar(40);

-- Khác hai bản sao trên, trích dẫn cũ khôi phục được: id người gửi tin gốc suy
-- ra từ chính bảng messages.
UPDATE messages m
SET reply_to_sender_id = p.sender_id
FROM messages p
WHERE m.reply_to_message_id = p.id
  AND m.reply_to_sender_id IS NULL;

-- Phục vụ UPDATE ... WHERE reply_to_sender_id = ? mỗi lần một user đổi tên.
CREATE INDEX idx_messages_reply_to_sender_id
    ON messages (reply_to_sender_id)
    WHERE reply_to_sender_id IS NOT NULL;
