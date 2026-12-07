package com.example.chat.common.ratelimit;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

@Target({ElementType.METHOD, ElementType.TYPE})
@Retention(RetentionPolicy.RUNTIME)
public @interface RateLimit {
    /** Kích thước tối đa của bucket (số token tích lũy tối đa). */
    int capacity() default 60;

    /** Số token nạp lại trong mỗi chu kỳ. */
    int refillTokens() default 60;

    /** Chu kỳ nạp lại tính bằng giây. */
    int refillSeconds() default 60;

    /** Loại định danh đối tượng giới hạn (USER hoặc IP). */
    RateLimitType type() default RateLimitType.USER;
}
