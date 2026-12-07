package com.example.chat.auth;

import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Component;

import java.util.UUID;

/**
 * BCrypt password hasher (giai đoạn 2).
 * Format hash do BCrypt sinh ra (vd "$2a$10$...") — chiều dài 60, encoder tự xử lý salt.
 */
@Component
public class PasswordHasher {

    private final BCryptPasswordEncoder encoder = new BCryptPasswordEncoder(10);

    /** Hash của một chuỗi ngẫu nhiên không ai biết — chỉ dùng cho {@link #spendMatchTime}. */
    private final String unmatchableHash = encoder.encode(UUID.randomUUID().toString());

    public String hash(String rawPassword) {
        return encoder.encode(rawPassword);
    }

    public boolean matches(String rawPassword, String stored) {
        if (stored == null || stored.isEmpty()) return false;
        return encoder.matches(rawPassword, stored);
    }

    /**
     * Tốn đúng một lần so BCrypt mà không so với mật khẩu của ai. Gọi khi username
     * không tồn tại: trả lỗi ngay thì mất ~10ms, còn so mật khẩu thật mất ~70ms —
     * chênh lệch đó đủ để dò ra tài khoản nào có thật (SEC-19).
     */
    public void spendMatchTime(String rawPassword) {
        encoder.matches(rawPassword, unmatchableHash);
    }
}
