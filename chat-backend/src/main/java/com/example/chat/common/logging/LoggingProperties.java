package com.example.chat.common.logging;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.List;

/**
 * Cấu hình dòng access log ở biên HTTP.
 *
 * <p>{@code excludedPaths} là các tiền tố đường dẫn không ghi log: mặc định gồm
 * {@code /api/health} vì mọi client đều nhịp gọi liên tục để dò kết nối — ghi lại
 * chỉ làm trôi log thật khỏi trần 50MB × 3 file của docker.
 */
@ConfigurationProperties(prefix = "app.logging")
public record LoggingProperties(long slowRequestMs, List<String> excludedPaths) {

    private static final long DEFAULT_SLOW_REQUEST_MS = 1000;
    private static final List<String> DEFAULT_EXCLUDED_PATHS = List.of("/api/health");

    public LoggingProperties {
        if (slowRequestMs <= 0) {
            slowRequestMs = DEFAULT_SLOW_REQUEST_MS;
        }
        if (excludedPaths == null || excludedPaths.isEmpty()) {
            excludedPaths = DEFAULT_EXCLUDED_PATHS;
        }
    }

    public static LoggingProperties defaults() {
        return new LoggingProperties(DEFAULT_SLOW_REQUEST_MS, DEFAULT_EXCLUDED_PATHS);
    }

    public boolean isExcluded(String path) {
        if (path == null) {
            return false;
        }
        return excludedPaths.stream().anyMatch(path::startsWith);
    }
}
