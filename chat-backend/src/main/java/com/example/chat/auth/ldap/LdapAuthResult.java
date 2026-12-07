package com.example.chat.auth.ldap;

/**
 * Kết quả một lượt xác thực với danh bạ. Dùng kiểu thay cho exception vì cả bốn
 * nhánh đều là kết quả bình thường của đăng nhập, và mỗi nhánh map sang một mã HTTP riêng.
 */
public sealed interface LdapAuthResult {

    /** Đúng mật khẩu (và thuộc nhóm được phép, nếu có cấu hình). */
    record Authenticated(LdapIdentity identity) implements LdapAuthResult {}

    /** Sai mật khẩu, không tìm thấy, tìm thấy nhiều hơn một, hoặc mật khẩu rỗng — không phân biệt. */
    record InvalidCredentials() implements LdapAuthResult {}

    /** Đúng mật khẩu nhưng không thuộc {@code allowed-group-dn}. */
    record NotInAllowedGroup() implements LdapAuthResult {}

    /** Lỗi hạ tầng: không kết nối được, hết thời gian chờ, tài khoản dịch vụ bị từ chối. */
    record Unavailable() implements LdapAuthResult {}
}
