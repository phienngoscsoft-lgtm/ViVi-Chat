package com.example.chat.license;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Cấu hình bản quyền on-premise.
 *
 * <p>Chỉ chứa đường dẫn file license. Cố ý KHÔNG có cờ bật/tắt kiểm tra: máy chủ
 * on-premise do khách hàng sở hữu nên mọi property đều đặt lại được qua biến môi
 * trường — một cờ {@code bypass} đồng nghĩa với việc tự tắt được bản quyền.
 * Quyết định có thực thi hay không nằm trong {@link LicenseCheckerService}.
 */
@ConfigurationProperties(prefix = "app.license")
public record LicenseProperties(String filePath) {

    private static final String DEFAULT_FILE_PATH = "license.key";

    public LicenseProperties {
        if (filePath == null || filePath.isBlank()) {
            filePath = DEFAULT_FILE_PATH;
        }
    }
}
