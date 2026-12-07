-- V39 — DB-02: Thống nhất chiến lược xoá user = SOFT-DELETE.
--
-- User KHÔNG bao giờ bị xoá cứng: UserAdminService.deactivateUser chỉ vô hiệu hoá
-- tài khoản (đổi password sang UUID ngẫu nhiên + prefix "[Đã khóa] " vào displayName
-- + xoá refresh token), giữ nguyên hàng trong bảng users để bảo toàn toàn vẹn lịch
-- sử tin nhắn.
--
-- Do đó FK messages.sender_id để NO ACTION (mặc định, đặt ở V27) là CỐ Ý: nó chặn
-- mọi lệnh DELETE user còn tin nhắn → thực thi bất biến soft-delete ngay ở tầng DB.
-- Ghi rõ intent lên constraint để người bảo trì sau không nhầm là "quên đặt ON DELETE"
-- và tự ý đổi sang CASCADE/SET NULL (sẽ làm mất hoặc mồ côi lịch sử tin nhắn).
COMMENT ON CONSTRAINT messages_sender_id_fkey ON messages IS
    'DB-02: NO ACTION cố ý — user chỉ soft-delete (không hard-delete). FK chặn xoá cứng user còn tin nhắn để giữ toàn vẹn lịch sử. Không đổi sang CASCADE/SET NULL nếu chưa có luồng hard-delete user.';
