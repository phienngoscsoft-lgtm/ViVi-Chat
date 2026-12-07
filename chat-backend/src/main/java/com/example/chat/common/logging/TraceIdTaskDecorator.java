package com.example.chat.common.logging;

import org.springframework.core.task.TaskDecorator;

/**
 * Chuyển traceId của request sang luồng nền nhận việc.
 *
 * <p>Publish realtime và push notification chạy trên pool riêng, nên nếu không
 * chuyển tiếp thì log lỗi Centrifugo/Firebase nằm rời rạc, không nối được với
 * request đã sinh ra chúng — đúng lúc cần nhất (tin nhắn gửi rồi mà máy kia không
 * nhận được) thì lại không truy ra được.
 *
 * <p>MDC được dọn ở khối finally: luồng trong pool được tái dùng, để sót traceId
 * sẽ khiến việc kế tiếp mang mã của request cũ — sai còn tệ hơn không có.
 */
public class TraceIdTaskDecorator implements TaskDecorator {

    @Override
    public Runnable decorate(Runnable task) {
        var traceId = RequestTrace.current();
        if (traceId == null) {
            return task;
        }
        return () -> {
            RequestTrace.resume(traceId);
            try {
                task.run();
            } finally {
                RequestTrace.clear();
            }
        };
    }
}
