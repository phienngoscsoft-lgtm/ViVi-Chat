-- Feature 030 — Kho cá nhân "My Documents" là loại hội thoại thứ ba.
--
-- V1 đặt CHECK (type IN ('dm', 'room')); cột varchar(8) đã đủ chỗ cho 'self'
-- nhưng ràng buộc thì chưa cho. Nới ràng buộc thay vì bỏ hẳn: giữ được lớp
-- bảo vệ chống ghi nhầm type do lỗi chính tả ở tầng ứng dụng.
ALTER TABLE conversations
    DROP CONSTRAINT conversations_type_check;

ALTER TABLE conversations
    ADD CONSTRAINT conversations_type_check
        CHECK (type IN ('dm', 'room', 'self'));

COMMENT ON COLUMN conversations.type IS
    'dm = hội thoại 1-1; room = nhóm; self = kho cá nhân My Documents (đúng 1 thành viên)';
