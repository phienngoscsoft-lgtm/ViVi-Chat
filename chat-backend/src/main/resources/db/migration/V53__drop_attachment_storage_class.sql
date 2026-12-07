-- Feature 031 — Gỡ hai cột mà V50 (đợt 1) đặt nhầm chỗ.
--
-- Diện lưu trữ đã chuyển sang `my_document_items` ở V52, vì một file có thể
-- xuất hiện ở nhiều nơi với vòng đời khác nhau (xem đầu V52).
--
-- AN TOÀN: 030 INV-11 ghi rõ đợt 1 chưa có luồng nào ghi TEMPORARY — mọi dòng
-- hiện có mang giá trị mặc định PERMANENT và chưa từng được đọc ở đâu. Không có
-- thông tin nào để mất.
--
-- Tách khỏi V52 có chủ đích: nếu phải lùi thì lùi riêng bước dọn này mà không
-- mất phần dữ liệu V52 đã nạp.
ALTER TABLE attachments
    DROP COLUMN storage_class,
    DROP COLUMN expires_at;
