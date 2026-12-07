package com.example.chat.chat.message.format;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 040 — Trần khối lượng định dạng của một tin nhắn (FR-021).
 *
 * <p>Không phải giới hạn trải nghiệm mà là van an toàn: tin gửi qua app không bao
 * giờ chạm tới, chỉ tin dựng tay mới vượt. Thiếu khoá hoặc giá trị ≤ 0 thì rơi về
 * mặc định.
 *
 * @param maxSpans     số đoạn kiểu chữ tối đa
 * @param maxListLines số dòng danh sách tối đa
 */
@ConfigurationProperties(prefix = "app.message-format")
public record MessageFormatProperties(int maxSpans, int maxListLines) {

    static final int DEFAULT_MAX_SPANS = 500;
    static final int DEFAULT_MAX_LIST_LINES = 500;

    public MessageFormatProperties {
        if (maxSpans <= 0) maxSpans = DEFAULT_MAX_SPANS;
        if (maxListLines <= 0) maxListLines = DEFAULT_MAX_LIST_LINES;
    }
}
