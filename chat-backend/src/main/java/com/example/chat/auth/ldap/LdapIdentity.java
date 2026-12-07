package com.example.chat.auth.ldap;

/**
 * Hồ sơ đọc từ danh bạ cho người vừa xác thực thành công. Chỉ sống trong một lượt
 * đăng nhập — không lưu. Các trường hồ sơ có thể null khi danh bạ không có thuộc tính.
 */
public record LdapIdentity(
        String dn,
        String displayName,
        String email,
        String department,
        String jobTitle
) {}
