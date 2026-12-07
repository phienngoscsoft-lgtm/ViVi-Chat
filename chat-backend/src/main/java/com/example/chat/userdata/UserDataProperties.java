package com.example.chat.userdata;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;
import java.time.ZoneId;

/**
 * Feature 045 — xuất / xoá dữ liệu người dùng.
 *
 * @param timeZone      múi giờ in trong bản xuất (giờ người đọc, không phải UTC)
 * @param exportLinkTtl thời gian sống của link tải bản xuất
 */
@ConfigurationProperties(prefix = "app.user-data")
public record UserDataProperties(ZoneId timeZone, Duration exportLinkTtl) {

    private static final ZoneId DEFAULT_TIME_ZONE = ZoneId.of("Asia/Ho_Chi_Minh");
    private static final Duration DEFAULT_LINK_TTL = Duration.ofMinutes(5);

    public UserDataProperties {
        timeZone = timeZone == null ? DEFAULT_TIME_ZONE : timeZone;
        exportLinkTtl = exportLinkTtl == null || exportLinkTtl.isNegative() || exportLinkTtl.isZero()
                ? DEFAULT_LINK_TTL : exportLinkTtl;
    }
}
