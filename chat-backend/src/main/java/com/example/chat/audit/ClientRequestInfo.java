package com.example.chat.audit;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.web.context.request.RequestContextHolder;
import org.springframework.web.context.request.ServletRequestAttributes;

/**
 * IP và thiết bị của request đang xử lý — chỗ DUY NHẤT trong nhật ký kiểm toán biết
 * tới HTTP, để các service gọi {@link AuditRecorder} vẫn không phụ thuộc web.
 *
 * <p>{@code getRemoteAddr()} đã là IP client thật vì Tomcat RemoteIpValve chỉ tin
 * {@code X-Forwarded-For} từ proxy nội bộ (SEC-04, {@code server.forward-headers-strategy}).
 * Không đọc thẳng header — client tự đặt được.
 */
record ClientRequestInfo(String ipAddress, String userAgent) {

    private static final ClientRequestInfo NONE = new ClientRequestInfo(null, null);

    /** Tác vụ chạy ngầm (không có request) → cả hai null. */
    static ClientRequestInfo current() {
        if (!(RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attributes)) {
            return NONE;
        }
        HttpServletRequest request = attributes.getRequest();
        return new ClientRequestInfo(request.getRemoteAddr(), request.getHeader("User-Agent"));
    }

    /**
     * {@code "METHOD /path"} của request hiện tại, hoặc null khi chạy ngầm. Cố ý bỏ query
     * string: có endpoint nhận token qua query, và nhật ký không bao giờ được chứa token.
     */
    static String currentRequestLine() {
        if (!(RequestContextHolder.getRequestAttributes() instanceof ServletRequestAttributes attributes)) {
            return null;
        }
        HttpServletRequest request = attributes.getRequest();
        return request.getMethod() + " " + request.getRequestURI();
    }
}
