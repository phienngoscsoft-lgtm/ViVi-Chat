package com.example.chat.notification;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;

/**
 * Job chạy ngầm định kỳ dọn bảng {@code device_tokens} để tránh tăng trưởng vô hạn (DB-03).
 *
 * <p>Xoá các device token đã "nguội" — không cập nhật {@code last_seen_at} lâu hơn grace period
 * (mặc định 90 ngày). Token FCM/APNs của thiết bị không còn hoạt động thường vô hiệu hoá phía
 * provider, nên xoá an toàn; nếu thiết bị hoạt động trở lại nó sẽ tự đăng ký token mới.
 */
@Component
public class DeviceTokenGcJob {

    private static final Logger log = LoggerFactory.getLogger(DeviceTokenGcJob.class);

    private final DeviceTokenRepository deviceTokenRepository;
    private final Duration gracePeriod;

    public DeviceTokenGcJob(
            DeviceTokenRepository deviceTokenRepository,
            @Value("${app.device-tokens.gc.grace-period:PT2160H}") Duration gracePeriod) {
        this.deviceTokenRepository = deviceTokenRepository;
        this.gracePeriod = gracePeriod;
    }

    @Scheduled(cron = "${app.device-tokens.gc.cron:0 50 3 * * *}")
    public void cleanup() {
        try {
            Instant before = Instant.now().minus(gracePeriod);
            int deleted = deviceTokenRepository.deleteStaleOlderThan(before);
            if (deleted > 0) {
                log.info("GC device_tokens: đã xoá {} token nguội (last_seen_at < {})", deleted, before);
            }
        } catch (Exception e) {
            log.error("Lỗi khi GC device_tokens: {}", e.getMessage(), e);
        }
    }
}
