-- Feature 030 — Diện lưu trữ của file đính kèm.
--
-- PERMANENT: giữ dài hạn, tính vào dung lượng đã dùng của chủ sở hữu.
-- TEMPORARY: giữ tạm (file quá lớn, hoặc gửi khi đã hết hạn mức) — không tính
--            vào dung lượng và sẽ bị dọn khi quá `expires_at`.
--
-- Đợt 1 CHƯA có luồng nào ghi TEMPORARY: cột vào sớm vì mỗi file phải được
-- phân loại NGAY tại thời điểm lưu; thêm cột ở đợt sau thì toàn bộ dữ liệu
-- đợt 1 không có nhãn và chỉ backfill được bằng phỏng đoán.
ALTER TABLE attachments
    ADD COLUMN storage_class varchar(16) NOT NULL DEFAULT 'PERMANENT'
        CHECK (storage_class IN ('PERMANENT', 'TEMPORARY')),
    ADD COLUMN expires_at    timestamptz;

-- Ràng buộc "expires_at có giá trị khi và chỉ khi TEMPORARY" (INV-09) chưa đặt
-- ở tầng DB: chưa luồng nào sinh TEMPORARY nên constraint sẽ chỉ là trang trí.
-- Đợt 2 thêm CHECK cùng lúc với luồng ghi.

COMMENT ON COLUMN attachments.storage_class IS
    'PERMANENT = giữ dài hạn và tính vào hạn mức; TEMPORARY = giữ tạm tới expires_at';
COMMENT ON COLUMN attachments.expires_at IS
    'Mốc hết hạn, chỉ có giá trị với storage_class = TEMPORARY';
