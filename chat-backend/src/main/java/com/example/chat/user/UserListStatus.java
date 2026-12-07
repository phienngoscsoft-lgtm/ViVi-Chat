package com.example.chat.user;

/** Bộ lọc trạng thái tài khoản cho danh sách quản trị. */
public enum UserListStatus {
    /** Chỉ tài khoản đang hoạt động — mặc định của màn hình. */
    ACTIVE,
    /** Chỉ tài khoản đã bị khoá. */
    DEACTIVATED,
    /** Cả hai. */
    ALL
}
