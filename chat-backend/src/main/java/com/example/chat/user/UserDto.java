package com.example.chat.user;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.CoverDto;
import com.example.chat.avatar.AvatarTrashEntity;

/**
 * Public response shape cho user.
 *
 * <p>Feature 015: thêm field {@code avatar} là {@link AvatarDto} (4 size URL).
 * {@code null} khi user chưa có avatar — client render fallback chữ cái.
 * V82: thêm {@code cover} (ảnh bìa hồ sơ), {@code null} khi chưa đặt.
 * V83: thêm {@code authSource} để client ẩn thao tác mật khẩu với tài khoản LDAP.
 * KHÔNG bao giờ trả {@code passwordHash}.
 */
public record UserDto(
        String id,
        String username,
        String displayName,
        AvatarDto avatar,
        CoverDto cover,
        String department,
        String jobTitle,
        String workEmail,
        UserRole role,
        boolean active,
        boolean mustChangePassword,
        AuthSource authSource
) {

    /** Map từ domain {@link User} sang DTO. {@code publicBaseUrl} là prefix MinIO/CDN. */
    public static UserDto from(User u, String publicBaseUrl) {
        return new UserDto(
                u.id(),
                u.username(),
                u.displayName(),
                AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER,
                        u.avatarBaseKey(), u.avatarMime(), publicBaseUrl),
                CoverDto.ofNullable(u.coverBaseKey(), u.coverMime(), publicBaseUrl),
                u.department(),
                u.jobTitle(),
                u.workEmail(),
                u.role(),
                u.isActive(),
                u.mustChangePassword(),
                u.authSource()
        );
    }
}
