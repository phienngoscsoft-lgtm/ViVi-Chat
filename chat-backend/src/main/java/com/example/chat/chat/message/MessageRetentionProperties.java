package com.example.chat.chat.message;

import org.slf4j.LoggerFactory;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 044 — chính sách lưu giữ tin nhắn của công ty.
 *
 * @param days      xoá vĩnh viễn tin cũ hơn chừng này ngày; 0 = giữ vĩnh viễn.
 *                  Có sàn {@value #MIN_DAYS}: xoá là không lấy lại được, nên một lỗi gõ
 *                  cấu hình ("1" thay vì "100") không được phép xoá sạch lịch sử.
 * @param batchSize số tin nạp mỗi lô
 * @param maxPerRun trần số tin xoá mỗi đêm — lần bật đầu tiên trên hệ thống có nhiều
 *                  năm lịch sử sẽ dọn dần qua nhiều đêm thay vì chạy tới sáng
 */
@ConfigurationProperties(prefix = "app.message.retention")
public record MessageRetentionProperties(int days, int batchSize, int maxPerRun) {

    static final int MIN_DAYS = 30;
    private static final int DEFAULT_BATCH_SIZE = 500;
    private static final int DEFAULT_MAX_PER_RUN = 50_000;

    public MessageRetentionProperties {
        if (days < 0) {
            days = 0;
        }
        if (days > 0 && days < MIN_DAYS) {
            LoggerFactory.getLogger(MessageRetentionProperties.class).warn(
                    "app.message.retention.days={} thấp hơn mức sàn — dùng {} ngày", days, MIN_DAYS);
            days = MIN_DAYS;
        }
        batchSize = batchSize > 0 ? batchSize : DEFAULT_BATCH_SIZE;
        maxPerRun = maxPerRun > 0 ? maxPerRun : DEFAULT_MAX_PER_RUN;
    }

    public boolean enabled() {
        return days > 0;
    }
}
