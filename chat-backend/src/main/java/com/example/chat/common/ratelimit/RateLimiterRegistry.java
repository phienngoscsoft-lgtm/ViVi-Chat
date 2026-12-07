package com.example.chat.common.ratelimit;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

@Component
public class RateLimiterRegistry {

    private final Map<String, TokenBucket> buckets = new ConcurrentHashMap<>();

    public boolean tryAcquire(String key, int capacity, int refillTokens, int refillSeconds, Instant now) {
        TokenBucket bucket = buckets.computeIfAbsent(key, k -> new TokenBucket(capacity, refillTokens, refillSeconds));
        return bucket.tryAcquire(now);
    }

    /**
     * Dọn dẹp định kỳ các bucket không có truy cập trong vòng 1 giờ qua.
     * Quét mỗi 10 phút.
     */
    @Scheduled(fixedDelay = 600_000L)
    public void cleanup() {
        cleanup(Instant.now());
    }

    /**
     * Hỗ trợ gọi thủ công hoặc truyền mốc thời gian phục vụ cho kiểm thử.
     */
    public void cleanup(Instant now) {
        Duration idleThreshold = Duration.ofHours(1);
        buckets.entrySet().removeIf(entry ->
                Duration.between(entry.getValue().getLastAccessTime(), now).compareTo(idleThreshold) > 0
        );
    }

    public int size() {
        return buckets.size();
    }

    public void clear() {
        buckets.clear();
    }
}
