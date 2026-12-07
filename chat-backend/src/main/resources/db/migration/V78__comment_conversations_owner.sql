-- V78 — Ghi rõ nghĩa thật của conversations.created_by ngay trong DB.
--
-- Tên cột nói "người tạo", nhưng chuyển quyền trưởng nhóm (tự chuyển, admin chỉ định, khoá
-- tài khoản trưởng nhóm) đều ghi đè cột này — nó là trưởng nhóm HIỆN TẠI, người tạo gốc
-- không còn lưu ở đâu. Ai đọc thẳng DB (báo cáo, điều tra) dễ hiểu nhầm (rà soát DB
-- 2026-09-26). Không đổi tên cột: mọi truy vấn native phải sửa theo mà không thêm gì
-- ngoài cái tên. Phía Java field đã mang tên ownerId.

COMMENT ON COLUMN conversations.created_by IS
    'Trưởng nhóm HIỆN TẠI (đổi khi chuyển quyền), không phải người tạo gốc. DM: người mở DM. Kho cá nhân: chủ kho.';
