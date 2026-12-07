package com.example.chat.chat.call.interaction;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 022 — Giới hạn cho bình chọn & Hỏi–Đáp trong cuộc gọi. Đẩy khỏi code
 * để chỉnh không cần build (Constitution III). Giá trị {@code <= 0} rơi về mặc
 * định an toàn để cấu hình thiếu không làm hỏng validate.
 */
@ConfigurationProperties(prefix = "app.call.interaction")
public record CallInteractionProperties(
        int pollQuestionMaxLength,
        int pollOptionMaxLength,
        int pollMinOptions,
        int pollMaxOptions,
        int questionTextMaxLength
) {
    public CallInteractionProperties {
        if (pollQuestionMaxLength <= 0) {
            pollQuestionMaxLength = 500;
        }
        if (pollOptionMaxLength <= 0) {
            pollOptionMaxLength = 200;
        }
        if (pollMinOptions <= 0) {
            pollMinOptions = 2;
        }
        if (pollMaxOptions <= 0) {
            pollMaxOptions = 10;
        }
        if (questionTextMaxLength <= 0) {
            questionTextMaxLength = 1000;
        }
    }
}
