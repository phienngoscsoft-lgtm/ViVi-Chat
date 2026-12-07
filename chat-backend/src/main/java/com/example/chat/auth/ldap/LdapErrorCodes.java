package com.example.chat.auth.ldap;

/** Mã lỗi API của feature 041 — client dựa vào đây để hiện thông báo riêng. */
public final class LdapErrorCodes {

    /** 403: đúng mật khẩu nhưng không thuộc nhóm được phép dùng ứng dụng. */
    public static final String ACCESS_DENIED = "LDAP_ACCESS_DENIED";

    /** 503: không liên lạc được máy chủ danh bạ hoặc tài khoản dịch vụ bị từ chối. */
    public static final String UNAVAILABLE = "LDAP_UNAVAILABLE";

    /** 400: tài khoản LDAP — mật khẩu đổi ở hệ thống của công ty, không đổi trong app. */
    public static final String PASSWORD_MANAGED_BY_LDAP = "PASSWORD_MANAGED_BY_LDAP";

    private LdapErrorCodes() {}
}
