package com.example.chat.user;

/**
 * Vai trò hệ thống của một tài khoản.
 *
 * <p>Thay cho cách cũ suy quyền admin từ {@code username == "admin"}: quyền là dữ
 * liệu, nên đổi được lúc chạy, có thể có nhiều admin, và tài khoản admin đổi tên
 * vẫn giữ quyền.
 */
public enum UserRole {
    /** Người dùng thường — chỉ dùng các chức năng chat. */
    USER,
    /** Quản trị viên — gọi được các endpoint quản trị nhân sự dưới {@code /api/users}. */
    ADMIN;

    /** Parse an toàn cho giá trị đọc từ DB hoặc request; giá trị lạ coi như {@link #USER}. */
    public static UserRole fromNullable(String raw) {
        if (raw == null) return USER;
        try {
            return valueOf(raw.trim().toUpperCase());
        } catch (IllegalArgumentException e) {
            return USER;
        }
    }
}
