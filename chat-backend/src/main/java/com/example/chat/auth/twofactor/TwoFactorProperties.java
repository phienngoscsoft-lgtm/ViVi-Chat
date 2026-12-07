package com.example.chat.auth.twofactor;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * Feature 043 — xác thực 2 lớp.
 *
 * @param enforcement   ai bắt buộc phải bật 2FA trước khi dùng app
 * @param issuer        tên hiện trong app Authenticator
 * @param encryptionKey khoá AES-256 (Base64, 32 byte) mã hoá secret trong DB. Trống →
 *                      suy ra từ {@code APP_JWT_SECRET}; khi đó đổi JWT secret sẽ làm mọi
 *                      người phải thiết lập 2FA lại, nên production nên đặt riêng.
 * @param challengeTtl  thời gian nhập mã sau khi đã đúng mật khẩu
 */
@ConfigurationProperties(prefix = "app.two-factor")
public record TwoFactorProperties(
        Enforcement enforcement,
        String issuer,
        String encryptionKey,
        Duration challengeTtl
) {
    public enum Enforcement {
        /** Ai muốn thì tự bật. */
        NONE,
        /** Tài khoản quản trị phải bật. */
        ADMINS,
        /** Mọi tài khoản phải bật. */
        ALL
    }

    private static final Duration DEFAULT_CHALLENGE_TTL = Duration.ofMinutes(5);

    public TwoFactorProperties {
        enforcement = enforcement == null ? Enforcement.NONE : enforcement;
        issuer = issuer == null || issuer.isBlank() ? "ViVi Chat" : issuer;
        encryptionKey = encryptionKey == null || encryptionKey.isBlank() ? null : encryptionKey;
        challengeTtl = challengeTtl == null || challengeTtl.isNegative() || challengeTtl.isZero()
                ? DEFAULT_CHALLENGE_TTL : challengeTtl;
    }

    /** Tài khoản này có bị buộc bật 2FA không. */
    public boolean requiresEnrollment(boolean isAdmin) {
        return enforcement == Enforcement.ALL || (enforcement == Enforcement.ADMINS && isAdmin);
    }
}
