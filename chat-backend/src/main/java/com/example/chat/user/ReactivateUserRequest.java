package com.example.chat.user;

import jakarta.validation.constraints.Size;

/**
 * Payload mở khoá tài khoản.
 *
 * @param password mật khẩu mới, tuỳ chọn — bỏ trống thì giữ nguyên mật khẩu cũ.
 *                 Bắt buộc đặt lại với những tài khoản bị khoá theo cách cũ (trước
 *                 V62), vì lúc đó mật khẩu đã bị ghi đè bằng chuỗi ngẫu nhiên.
 */
public record ReactivateUserRequest(
        @Size(max = 128) String password
) {}
