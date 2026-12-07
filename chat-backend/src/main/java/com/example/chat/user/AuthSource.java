package com.example.chat.user;

/**
 * Nơi giữ mật khẩu của tài khoản (V83, feature 041).
 *
 * <p>Hai nguồn không bao giờ chuyển qua lại: tài khoản {@link #LOCAL} chỉ nhận mật
 * khẩu nội bộ dù danh bạ có người trùng tên — chống người kiểm soát danh bạ chiếm
 * tài khoản quản trị.
 */
public enum AuthSource {
    /** Mật khẩu BCrypt lưu trong ứng dụng. */
    LOCAL,
    /** Mật khẩu nằm ở danh bạ công ty (Active Directory / OpenLDAP). */
    LDAP
}
