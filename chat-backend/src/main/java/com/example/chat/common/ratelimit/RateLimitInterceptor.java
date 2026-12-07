package com.example.chat.common.ratelimit;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerInterceptor;

import java.time.Instant;

@Component
public class RateLimitInterceptor implements HandlerInterceptor {

    private final RateLimiterRegistry registry;
    private boolean enabled;

    public RateLimitInterceptor(RateLimiterRegistry registry,
                                @Value("${app.ratelimit.enabled:true}") boolean enabled) {
        this.registry = registry;
        this.enabled = enabled;
    }

    public void setEnabled(boolean enabled) {
        this.enabled = enabled;
    }

    public boolean isEnabled() {
        return this.enabled;
    }

    @Override
    public boolean preHandle(HttpServletRequest request, HttpServletResponse response, Object handler) {
        if (!enabled) {
            return true;
        }

        if (!(handler instanceof HandlerMethod handlerMethod)) {
            return true;
        }

        RateLimit rateLimit = handlerMethod.getMethodAnnotation(RateLimit.class);
        if (rateLimit == null) {
            rateLimit = handlerMethod.getBeanType().getAnnotation(RateLimit.class);
        }

        if (rateLimit != null) {
            String clientKey = resolveKey(request, rateLimit);
            // Kết hợp thông tin định danh và thông tin method để tránh xung đột key
            String limitKey = String.format("%s:%s:%s",
                    rateLimit.type(),
                    clientKey,
                    handlerMethod.getMethod().toString());

            boolean acquired = registry.tryAcquire(
                    limitKey,
                    rateLimit.capacity(),
                    rateLimit.refillTokens(),
                    rateLimit.refillSeconds(),
                    Instant.now()
            );

            if (!acquired) {
                throw new ApiException(
                        HttpStatus.TOO_MANY_REQUESTS,
                        "TOO_MANY_REQUESTS",
                        "Too many requests. Please try again later."
                );
            }
        }

        return true;
    }

    private String resolveKey(HttpServletRequest request, RateLimit rateLimit) {
        if (rateLimit.type() == RateLimitType.USER) {
            Object userId = request.getAttribute(AuthFilter.USER_ID_ATTR);
            if (userId != null) {
                return userId.toString();
            }
        }

        // SEC-04: KHÔNG đọc X-Forwarded-For trực tiếp — header này do client tự đặt,
        // đổi mỗi request là một bucket mới → bypass rate-limit login/register.
        // Việc phân giải IP thật đứng sau proxy tin cậy do Tomcat RemoteIpValve đảm nhiệm
        // (server.forward-headers-strategy=NATIVE): getRemoteAddr() chỉ trả IP từ XFF khi
        // peer nằm trong internal-proxies, ngược lại là IP kết nối trực tiếp. Ở đây chỉ
        // lấy IP đã được xác thực đó làm khoá.
        return request.getRemoteAddr();
    }
}
