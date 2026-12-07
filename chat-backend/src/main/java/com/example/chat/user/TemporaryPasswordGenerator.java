package com.example.chat.user;

import org.springframework.stereotype.Component;

import java.security.SecureRandom;

/**
 * Sinh mật khẩu tạm cho luồng "admin đặt lại mật khẩu hộ".
 *
 * <p>Mật khẩu này thường được đọc qua điện thoại hoặc gõ tay từ màn hình admin,
 * nên bảng ký tự cố tình bỏ những cặp dễ đọc nhầm ({@code 0/O}, {@code 1/l/I}) và
 * chuỗi được chia nhóm bằng dấu gạch. Nó chỉ sống tới lần đăng nhập kế tiếp — sau
 * đó người dùng bắt buộc đặt mật khẩu riêng — nhưng vẫn sinh bằng
 * {@link SecureRandom} vì trong khoảng đó nó là mật khẩu thật.
 */
@Component
public class TemporaryPasswordGenerator {

    /** Bỏ 0, O, 1, l, I để không đọc nhầm khi admin đọc cho nhân viên. */
    private static final String ALPHABET = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    private static final int GROUP_COUNT = 3;
    private static final int GROUP_LENGTH = 4;
    private static final char GROUP_SEPARATOR = '-';

    private final SecureRandom random = new SecureRandom();

    /** Ví dụ: {@code Kt7m-2xQp-9RdW} — 12 ký tự ngẫu nhiên, dài hơn mức tối thiểu 8. */
    public String generate() {
        var password = new StringBuilder(GROUP_COUNT * GROUP_LENGTH + GROUP_COUNT - 1);
        for (int group = 0; group < GROUP_COUNT; group++) {
            if (group > 0) password.append(GROUP_SEPARATOR);
            for (int i = 0; i < GROUP_LENGTH; i++) {
                password.append(ALPHABET.charAt(random.nextInt(ALPHABET.length())));
            }
        }
        return password.toString();
    }
}
