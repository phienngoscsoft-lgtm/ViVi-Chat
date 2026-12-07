package com.example.chat.appupdate;

import com.example.chat.common.ApiException;

import java.util.Arrays;

/**
 * Nền tảng phát hành app. Giá trị lưu DB là chữ thường (khớp CHECK constraint ở
 * V65) nên mọi chuyển đổi đi qua đây, không tự viết {@code toLowerCase()} rải rác.
 */
public enum AppPlatform {
    ANDROID,
    IOS,
    WINDOWS,
    MACOS,
    LINUX,
    WEB;

    /** Giá trị lưu trong cột {@code app_releases.platform}. */
    public String storedValue() {
        return name().toLowerCase();
    }

    /** @throws ApiException 400 khi nền tảng không nằm trong danh sách hỗ trợ */
    public static AppPlatform parse(String raw) {
        if (raw != null) {
            for (AppPlatform platform : values()) {
                if (platform.storedValue().equalsIgnoreCase(raw.trim())) return platform;
            }
        }
        throw ApiException.badRequest("VALIDATION_FAILED",
                "Nền tảng không hợp lệ. Giá trị cho phép: "
                        + Arrays.stream(values()).map(AppPlatform::storedValue).toList());
    }
}
