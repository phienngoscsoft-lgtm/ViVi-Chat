package com.example.chat.common;

import com.example.chat.common.logging.RequestTrace;

import java.time.Instant;

/**
 * Envelope lỗi chuẩn của API. {@code traceId} là mã của chính request bị lỗi
 * (cũng nằm ở header {@code X-Request-Id}) — người dùng đọc được trên màn hình
 * và gửi kèm khi báo lỗi, người vận hành grep thẳng mã đó trong log.
 */
public record ApiError(
        String error,
        String message,
        Instant timestamp,
        String traceId
) {
    public static ApiError of(String error, String message) {
        return new ApiError(error, message, Instant.now(), RequestTrace.current());
    }
}
