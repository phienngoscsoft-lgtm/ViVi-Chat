package com.example.chat.user;

import java.time.Instant;

/**
 * Domain record bất biến của user — chỉ dùng cho luồng xuyên package.
 * Feature 015: bổ sung {@code avatarBaseKey} + {@code avatarMime} (cả hai có thể null);
 * 2 field là dữ liệu nguyên thuỷ để DTO mapper sinh {@link com.example.chat.avatar.AvatarDto}.
 * V62: bổ sung {@code role} (quyền quản trị) và {@code deactivatedAt} (null = đang hoạt động).
 * V63: bổ sung {@code mustChangePassword} (mật khẩu hiện tại do admin đặt hộ).
 * V82: bổ sung {@code coverBaseKey} + {@code coverMime} — ảnh bìa hồ sơ (có thể null).
 * V83: bổ sung {@code authSource} — mật khẩu nằm ở ứng dụng hay ở danh bạ LDAP.
 */
public record User(
        String id,
        String username,
        String passwordHash,
        String displayName,
        Instant createdAt,
        String avatarBaseKey,
        String avatarMime,
        String department,
        String jobTitle,
        String workEmail,
        UserRole role,
        Instant deactivatedAt,
        boolean mustChangePassword,
        String coverBaseKey,
        String coverMime,
        AuthSource authSource
) {
    /** Tài khoản nội bộ — giữ chữ ký cũ cho các nơi tạo user không quan tâm nguồn xác thực. */
    public User(String id, String username, String passwordHash, String displayName, Instant createdAt,
                String avatarBaseKey, String avatarMime, String department, String jobTitle,
                String workEmail, UserRole role, Instant deactivatedAt, boolean mustChangePassword,
                String coverBaseKey, String coverMime) {
        this(id, username, passwordHash, displayName, createdAt, avatarBaseKey, avatarMime,
                department, jobTitle, workEmail, role, deactivatedAt, mustChangePassword,
                coverBaseKey, coverMime, AuthSource.LOCAL);
    }

    /** Hồ sơ chưa có ảnh bìa — giữ chữ ký cũ cho các nơi tạo user không quan tâm ảnh bìa. */
    public User(String id, String username, String passwordHash, String displayName, Instant createdAt,
                String avatarBaseKey, String avatarMime, String department, String jobTitle,
                String workEmail, UserRole role, Instant deactivatedAt, boolean mustChangePassword) {
        this(id, username, passwordHash, displayName, createdAt, avatarBaseKey, avatarMime,
                department, jobTitle, workEmail, role, deactivatedAt, mustChangePassword, null, null);
    }

    public User(String id, String username, String passwordHash, String displayName, Instant createdAt, String avatarBaseKey, String avatarMime) {
        this(id, username, passwordHash, displayName, createdAt, avatarBaseKey, avatarMime, null, null, null,
                UserRole.USER, null, false);
    }

    public boolean isAdmin() {
        return role == UserRole.ADMIN;
    }

    public boolean isActive() {
        return deactivatedAt == null;
    }

    /** Mật khẩu do danh bạ công ty quản lý — ứng dụng không đổi/đặt lại được. */
    public boolean isLdapAccount() {
        return authSource == AuthSource.LDAP;
    }
}
