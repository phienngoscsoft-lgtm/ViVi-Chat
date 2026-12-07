-- V80 — Feature 039 — Sticker cá nhân ("Sticker của tôi").
--
-- Sticker cá nhân nằm CHUNG bảng `stickers` với sticker hệ thống (feature 011): tin
-- nhắn tham chiếu sticker theo mã qua metadata.sticker_id, và mọi lối đọc (hàng tin,
-- bookmark, payload realtime, chuyển tiếp) đều tra bảng này. Cùng bảng thì không lối
-- nào phải học thêm một nguồn thứ hai — sót một lối là tin hiện "Sticker không khả dụng".
--
-- Sticker cá nhân không thuộc pack nào nên danh mục sticker hệ thống (đi theo pack)
-- không bao giờ trả chúng ra.

-- 1. Ảnh đã xử lý, định danh theo SHA-256 nội dung. Nhiều sticker (của một hay nhiều
--    người) dùng chung một ảnh — lưu thành sticker từ tin của người khác không sinh
--    thêm file. Không có ref_count: "còn ai dùng" tra thẳng stickers.image_hash (có
--    index), vì một bộ đếm phải cộng/trừ đúng ở mọi lối gửi/xoá là chỗ dễ sót hơn.
CREATE TABLE sticker_images (
    hash        varchar(64)  PRIMARY KEY,
    object_key  varchar(200) NOT NULL,
    url         varchar(500) NOT NULL,
    mime        varchar(32)  NOT NULL CHECK (mime IN ('image/png', 'image/jpeg')),
    width       int          NOT NULL CHECK (width > 0),
    height      int          NOT NULL CHECK (height > 0),
    size_bytes  int          NOT NULL CHECK (size_bytes > 0),
    created_at  timestamptz  NOT NULL DEFAULT now()
);

COMMENT ON TABLE sticker_images IS
    'Ảnh sticker cá nhân đã xử lý (≤512px, PNG/JPEG), khoá theo SHA-256 nội dung; object ở chat-attachments/sticker/personal/.';

-- 2. Mở rộng stickers. pack_id thôi bắt buộc: đúng một trong pack_id / owner_user_id.
ALTER TABLE stickers ALTER COLUMN pack_id DROP NOT NULL;

-- ON DELETE CASCADE an toàn: user đã từng gửi tin thì không xoá cứng được
-- (messages.sender_id là FK RESTRICT), nên cascade chỉ dọn sticker của tài khoản chưa
-- gửi gì — không tin nào trỏ tới chúng.
ALTER TABLE stickers ADD COLUMN owner_user_id varchar(40) REFERENCES users(id) ON DELETE CASCADE;
ALTER TABLE stickers ADD COLUMN image_hash    varchar(64) REFERENCES sticker_images(hash);
ALTER TABLE stickers ADD COLUMN collected_at  timestamptz;
ALTER TABLE stickers ADD COLUMN hidden_at     timestamptz;
ALTER TABLE stickers ADD COLUMN first_sent_at timestamptz;

ALTER TABLE stickers ADD CONSTRAINT ck_stickers_system_xor_personal
    CHECK ((pack_id IS NULL) <> (owner_user_id IS NULL));
ALTER TABLE stickers ADD CONSTRAINT ck_stickers_personal_fields
    CHECK (owner_user_id IS NULL OR (image_hash IS NOT NULL AND collected_at IS NOT NULL));

-- Một người không giữ hai sticker cùng ảnh: tạo lặp do mạng chập chờn (cùng bytes →
-- cùng hash) rơi vào sticker có sẵn thay vì nhân đôi và trừ lượt hai lần.
CREATE UNIQUE INDEX uq_stickers_owner_image
    ON stickers (owner_user_id, image_hash)
    WHERE owner_user_id IS NOT NULL;

-- Liệt kê "Của tôi" (mới nhất trước) và đếm trần sticker đang có.
CREATE INDEX idx_stickers_owner_active
    ON stickers (owner_user_id, collected_at DESC)
    WHERE owner_user_id IS NOT NULL AND hidden_at IS NULL;

-- "Còn sticker nào dùng ảnh này không?" trước khi xoá file.
CREATE INDEX idx_stickers_image_hash
    ON stickers (image_hash)
    WHERE image_hash IS NOT NULL;

COMMENT ON COLUMN stickers.owner_user_id IS
    'Chủ sticker cá nhân (feature 039). NULL = sticker hệ thống thuộc pack_id.';
COMMENT ON COLUMN stickers.collected_at IS
    'Lúc thêm hoặc khôi phục vào bộ sưu tập — thứ tự hiển thị "Của tôi".';
COMMENT ON COLUMN stickers.hidden_at IS
    'Đã xoá khỏi bộ sưu tập nhưng giữ dòng vì từng được gửi: tin cũ vẫn phải hiện.';
COMMENT ON COLUMN stickers.first_sent_at IS
    'Lần đầu được gửi. Đặt lúc gửi để khỏi quét messages (sticker_id nằm trong JSONB, không index) khi quyết định ẩn hay xoá hẳn.';

-- 3. Lượt tạo trong ngày. Mỗi lần ghi đều dọn ngày cũ của chính người đó, nên bảng giữ
--    tối đa một dòng mỗi người mà không cần job dọn.
CREATE TABLE personal_sticker_daily_usage (
    user_id     varchar(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    usage_date  date        NOT NULL,
    used_count  int         NOT NULL CHECK (used_count >= 0),
    PRIMARY KEY (user_id, usage_date)
);

COMMENT ON TABLE personal_sticker_daily_usage IS
    'Số lượt tạo/lưu/khôi phục sticker cá nhân theo ngày lịch (múi giờ app.personal-sticker.quota-zone).';
