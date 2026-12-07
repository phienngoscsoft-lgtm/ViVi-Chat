-- V65 — Bản phát hành app theo nền tảng, để app tự biết mình đã cũ.
--
-- Trước bản này app không có cách nào biết có bản mới: mọi lần cập nhật đều phải
-- gửi file thủ công và người dùng có thể chạy bản cũ hàng tháng mà không ai hay.
--
-- Mỗi dòng là MỘT bản phát hành đã công bố cho MỘT nền tảng. "Bản mới nhất" là
-- dòng có version_code lớn nhất của nền tảng đó — không có cột "is_latest" để
-- khỏi phải giữ đồng bộ hai nguồn sự thật.

CREATE TABLE IF NOT EXISTS app_releases (
    id                          varchar(40)  PRIMARY KEY,
    platform                    varchar(20)  NOT NULL,
    version_name                varchar(40)  NOT NULL,
    version_code                integer      NOT NULL,
    min_supported_version_code  integer      NOT NULL DEFAULT 0,
    download_url                varchar(1000),
    release_notes               text,
    published_at                timestamptz  NOT NULL,
    published_by                varchar(40)  NOT NULL,

    CONSTRAINT app_releases_platform_check CHECK (
        platform IN ('android', 'ios', 'windows', 'macos', 'linux', 'web')
    ),
    -- Công bố lại cùng một version_code cho cùng nền tảng là lỗi thao tác, không
    -- phải ý đồ: hai dòng cùng số sẽ khiến "bản mới nhất" phụ thuộc thứ tự ngẫu
    -- nhiên của truy vấn.
    CONSTRAINT app_releases_platform_version_unique UNIQUE (platform, version_code)
);

-- Truy vấn duy nhất đường nóng: lấy version_code lớn nhất của một nền tảng.
CREATE INDEX IF NOT EXISTS idx_app_releases_platform_version
    ON app_releases (platform, version_code DESC);

COMMENT ON COLUMN app_releases.version_code IS
    'Số nguyên tăng dần — phần sau dấu + trong pubspec.yaml (1.0.0+2 → 2). Đây là thứ dùng để so sánh, không phải version_name.';
COMMENT ON COLUMN app_releases.min_supported_version_code IS
    'Bản thấp hơn số này bị coi là hết hỗ trợ (backend đã đổi API kiểu phá vỡ tương thích) → app buộc phải cập nhật.';
COMMENT ON COLUMN app_releases.download_url IS
    'Nơi tải bản cài. NULL với iOS vì chỉ đi qua TestFlight/App Store.';
