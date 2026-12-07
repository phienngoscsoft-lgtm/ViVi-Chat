package com.example.chat.presence;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 036 — Trạng thái hoạt động.
 *
 * <p>{@code scanIntervalMs}: chu kỳ hỏi Centrifugo xem ai đang mở ứng dụng.
 * {@code onlineWindowSeconds}: khoảng ân hạn — còn trong khoảng này thì vẫn coi
 * là "đang hoạt động" (FR-007), cũng chính là thứ giữ cho người bấm home rồi
 * quay lại không bị nhấp nháy sang "đã rời đi".
 * {@code retentionDays}: giữ mốc bao lâu trước khi dọn khỏi bộ nhớ.
 * {@code maxBatchSize}: trần số userId mỗi lần hỏi, chặn client hỏi càn.
 * {@code peerCacheTtlSeconds}: hạn nhớ tạm tập người có quan hệ hội thoại.
 */
@ConfigurationProperties(prefix = "app.presence")
public record PresenceProperties(
        long scanIntervalMs,
        int onlineWindowSeconds,
        int retentionDays,
        int maxBatchSize,
        int peerCacheTtlSeconds
) {

    private static final long DEFAULT_SCAN_INTERVAL_MS = 20_000L;
    private static final int DEFAULT_ONLINE_WINDOW_SECONDS = 60;
    private static final int DEFAULT_RETENTION_DAYS = 30;
    private static final int DEFAULT_MAX_BATCH_SIZE = 200;
    private static final int DEFAULT_PEER_CACHE_TTL_SECONDS = 60;

    /**
     * Bất biến: khoảng ân hạn phải đủ chỗ cho ít nhất hai chu kỳ quét. Nếu không,
     * một lần quét trượt (Centrifugo chậm, mạng chớp) là đủ đẩy người đang online
     * sang "đã rời đi" — đúng kiểu nhấp nháy mà tính năng này sinh ra để chữa.
     * Fail fast lúc khởi động thay vì để người dùng phát hiện hộ.
     */
    public PresenceProperties {
        if (scanIntervalMs <= 0) {
            scanIntervalMs = DEFAULT_SCAN_INTERVAL_MS;
        }
        if (onlineWindowSeconds <= 0) {
            onlineWindowSeconds = DEFAULT_ONLINE_WINDOW_SECONDS;
        }
        if (retentionDays <= 0) {
            retentionDays = DEFAULT_RETENTION_DAYS;
        }
        if (maxBatchSize <= 0) {
            maxBatchSize = DEFAULT_MAX_BATCH_SIZE;
        }
        if (peerCacheTtlSeconds <= 0) {
            peerCacheTtlSeconds = DEFAULT_PEER_CACHE_TTL_SECONDS;
        }
        long onlineWindowMs = onlineWindowSeconds * 1000L;
        if (onlineWindowMs < 2 * scanIntervalMs) {
            throw new IllegalArgumentException(
                    "app.presence.online-window-seconds (" + onlineWindowSeconds + "s) phải lớn hơn hoặc bằng "
                            + "2 lần app.presence.scan-interval-ms (" + scanIntervalMs + "ms), "
                            + "nếu không trạng thái sẽ nhấp nháy khi một lần quét bị trượt");
        }
    }
}
