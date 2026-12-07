package com.example.chat.chat.sticker.personal;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;
import java.time.ZoneId;

/**
 * Feature 039 — Giới hạn của sticker cá nhân (FR-023).
 *
 * <p>Tách khỏi {@code AppProperties} như {@code AvatarProperties}: sticker cá nhân là
 * module riêng, và mọi con số ở đây là van để từng bản cài on-premise nới/siết theo
 * máy của mình mà không sửa code. Thiếu khoá hoặc giá trị vô nghĩa (≤ 0) thì rơi về
 * mặc định đã thống nhất với chủ dự án.
 *
 * @param maxActivePerUser        số sticker đang có tối đa trong "Của tôi" (FR-019)
 * @param dailyCreateLimit        lượt tạo/lưu/khôi phục tối đa mỗi ngày (FR-020)
 * @param quotaZone               múi giờ tính "ngày" của lượt. Mặc định giờ Việt Nam vì
 *                                container backend chạy UTC — dùng múi giờ máy thì ngày
 *                                mới bắt đầu lúc 7 giờ sáng
 * @param maxUploadBytes          trần dung lượng file gửi lên (FR-014)
 * @param maxInputEdge            trần mỗi cạnh của ảnh gửi lên, kiểm trên header trước
 *                                khi giải mã (FR-015)
 * @param maxAspectRatio          tỉ lệ cạnh dài / cạnh ngắn tối đa
 * @param outputMaxEdge           cạnh dài của sticker sau xử lý (FR-008)
 * @param outputMaxBytes          dung lượng tối đa của sticker sau xử lý (FR-010)
 * @param maxConcurrentProcessing số ảnh xử lý cùng lúc trên toàn backend (FR-017)
 * @param processingWaitTimeout   thời gian chờ tới lượt xử lý trước khi báo bận
 */
@ConfigurationProperties(prefix = "app.personal-sticker")
public record PersonalStickerProperties(
        int maxActivePerUser,
        int dailyCreateLimit,
        String quotaZone,
        long maxUploadBytes,
        int maxInputEdge,
        double maxAspectRatio,
        int outputMaxEdge,
        int outputMaxBytes,
        int maxConcurrentProcessing,
        Duration processingWaitTimeout
) {
    static final int DEFAULT_MAX_ACTIVE_PER_USER = 100;
    static final int DEFAULT_DAILY_CREATE_LIMIT = 30;
    static final String DEFAULT_QUOTA_ZONE = "Asia/Ho_Chi_Minh";
    static final long DEFAULT_MAX_UPLOAD_BYTES = 5L * 1024 * 1024;
    static final int DEFAULT_MAX_INPUT_EDGE = 4096;
    static final double DEFAULT_MAX_ASPECT_RATIO = 4.0;
    static final int DEFAULT_OUTPUT_MAX_EDGE = 512;
    static final int DEFAULT_OUTPUT_MAX_BYTES = 500 * 1024;
    static final int DEFAULT_MAX_CONCURRENT_PROCESSING = 2;
    static final Duration DEFAULT_PROCESSING_WAIT_TIMEOUT = Duration.ofSeconds(30);

    public PersonalStickerProperties {
        if (maxActivePerUser <= 0) maxActivePerUser = DEFAULT_MAX_ACTIVE_PER_USER;
        if (dailyCreateLimit <= 0) dailyCreateLimit = DEFAULT_DAILY_CREATE_LIMIT;
        if (quotaZone == null || quotaZone.isBlank()) quotaZone = DEFAULT_QUOTA_ZONE;
        if (maxUploadBytes <= 0) maxUploadBytes = DEFAULT_MAX_UPLOAD_BYTES;
        if (maxInputEdge <= 0) maxInputEdge = DEFAULT_MAX_INPUT_EDGE;
        if (maxAspectRatio < 1.0) maxAspectRatio = DEFAULT_MAX_ASPECT_RATIO;
        if (outputMaxEdge <= 0) outputMaxEdge = DEFAULT_OUTPUT_MAX_EDGE;
        if (outputMaxBytes <= 0) outputMaxBytes = DEFAULT_OUTPUT_MAX_BYTES;
        if (maxConcurrentProcessing <= 0) maxConcurrentProcessing = DEFAULT_MAX_CONCURRENT_PROCESSING;
        if (processingWaitTimeout == null || processingWaitTimeout.isNegative()) {
            processingWaitTimeout = DEFAULT_PROCESSING_WAIT_TIMEOUT;
        }
    }

    /** Múi giờ tính ngày của lượt tạo. Sai tên múi giờ thì hỏng ngay lúc khởi động. */
    public ZoneId quotaZoneId() {
        return ZoneId.of(quotaZone);
    }
}
