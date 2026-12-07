package com.example.chat.auth.ldap;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.time.Duration;

/**
 * Feature 041 — kết nối tới danh bạ công ty để xác thực đăng nhập.
 *
 * <p>Luồng search-then-bind: bind bằng tài khoản dịch vụ ({@code bindDn}) để tìm
 * người dùng theo {@code userSearchFilter} trong {@code userSearchBase}, rồi bind lại
 * bằng DN của người đó với mật khẩu họ gõ. {@code {0}} trong filter được thay bằng
 * tên đăng nhập đã escape. Ví dụ: AD {@code (&(objectClass=user)(sAMAccountName={0}))},
 * OpenLDAP {@code (uid={0})}.
 *
 * <p>{@code allowedGroupDn} rỗng nghĩa là mọi người tìm thấy trong {@code userSearchBase}
 * đều được đăng nhập.
 */
@ConfigurationProperties(prefix = "app.auth.ldap")
public record LdapProperties(
        boolean enabled,
        String url,
        boolean startTls,
        String bindDn,
        String bindPassword,
        String userSearchBase,
        String userSearchFilter,
        String displayNameAttribute,
        String emailAttribute,
        String departmentAttribute,
        String jobTitleAttribute,
        String groupMembershipAttribute,
        String allowedGroupDn,
        Duration connectTimeout,
        Duration readTimeout
) {
    private static final String USERNAME_PLACEHOLDER = "{0}";
    private static final Duration DEFAULT_TIMEOUT = Duration.ofSeconds(5);

    public LdapProperties {
        userSearchFilter = blankToDefault(userSearchFilter, "(uid=" + USERNAME_PLACEHOLDER + ")");
        displayNameAttribute = blankToDefault(displayNameAttribute, "displayName");
        emailAttribute = blankToDefault(emailAttribute, "mail");
        departmentAttribute = blankToDefault(departmentAttribute, "department");
        jobTitleAttribute = blankToDefault(jobTitleAttribute, "title");
        groupMembershipAttribute = blankToDefault(groupMembershipAttribute, "memberOf");
        allowedGroupDn = blankToNull(allowedGroupDn);
        connectTimeout = positiveOrDefault(connectTimeout);
        readTimeout = positiveOrDefault(readTimeout);
        if (enabled) {
            requireConfigured("url", url);
            requireConfigured("user-search-base", userSearchBase);
            if (!userSearchFilter.contains(USERNAME_PLACEHOLDER)) {
                throw new IllegalStateException(
                        "app.auth.ldap.user-search-filter phải chứa " + USERNAME_PLACEHOLDER);
            }
        }
    }

    /** Có lọc theo nhóm hay không. */
    public boolean restrictsToGroup() {
        return allowedGroupDn != null;
    }

    /** Filter tìm người dùng, với tên đăng nhập đã được escape theo RFC 4515. */
    public String searchFilterFor(String escapedUsername) {
        return userSearchFilter.replace(USERNAME_PLACEHOLDER, escapedUsername);
    }

    private static void requireConfigured(String key, String value) {
        if (value == null || value.isBlank()) {
            throw new IllegalStateException("app.auth.ldap." + key + " bắt buộc khi bật đăng nhập LDAP");
        }
    }

    private static String blankToDefault(String value, String fallback) {
        return value == null || value.isBlank() ? fallback : value;
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value;
    }

    private static Duration positiveOrDefault(Duration value) {
        return value == null || value.isNegative() || value.isZero() ? DEFAULT_TIMEOUT : value;
    }
}
