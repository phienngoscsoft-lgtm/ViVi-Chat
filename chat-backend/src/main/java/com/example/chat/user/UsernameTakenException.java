package com.example.chat.user;

/**
 * Username (không phân biệt hoa thường) đã thuộc về một tài khoản khác — kể cả khi
 * tài khoản đó vừa được tạo bởi một lượt đăng ký song song lọt qua bước kiểm tra
 * trước của service. Service dịch lỗi này thành 409 như khi username đã tồn tại.
 */
public class UsernameTakenException extends RuntimeException {

    public UsernameTakenException(String username, Throwable cause) {
        super("Username đã tồn tại: " + username, cause);
    }
}
