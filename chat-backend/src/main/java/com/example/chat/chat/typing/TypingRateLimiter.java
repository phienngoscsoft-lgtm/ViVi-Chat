package com.example.chat.chat.typing;

import com.example.chat.config.AppProperties;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Feature 004 — Rate-limit phát tín hiệu typing.
 *
 * Bucket in-memory: mỗi cặp ({@code userId}, {@code dmKey}) chỉ được publish
 * tối đa một lần trong cửa sổ {@code app.typing.debounce-seconds}. Đủ cho scale
 * giai đoạn 1 (single-instance backend); khi scale ngang, thay bằng Redis
 * SETNX hoặc Bucket4j.
 *
 * Janitor chạy mỗi 60s xoá các entry quá cũ để tránh leak RAM khi user spam
 * rồi rời channel.
 */
@Component
public class TypingRateLimiter {

    /** Bucket cũ hơn ngưỡng này thì janitor xoá. */
    static final Duration STALE_THRESHOLD = Duration.ofSeconds(60);

    private final Map<TypingKey, Instant> lastEmit = new ConcurrentHashMap<>();
    private final Duration minInterval;

    public TypingRateLimiter(AppProperties props) {
        AppProperties.Typing typing = props.typing() != null
                ? props.typing()
                : AppProperties.defaultTyping();
        this.minInterval = Duration.ofSeconds(typing.debounceSeconds());
    }

    /**
     * Trả {@code true} nếu cặp ({@code userId}, {@code dmKey}) chưa publish
     * trong cửa sổ debounce — đồng thời cập nhật mốc thời gian. Trả
     * {@code false} (không cập nhật) nếu vẫn đang trong cửa sổ.
     */
    public boolean tryAcquire(String userId, String dmKey, Instant now) {
        TypingKey key = new TypingKey(userId, dmKey);
        Instant prev = lastEmit.get(key);
        if (prev != null && Duration.between(prev, now).compareTo(minInterval) < 0) {
            return false;
        }
        lastEmit.put(key, now);
        return true;
    }

    @Scheduled(fixedDelay = 60_000L)
    void cleanup() {
        cleanup(Instant.now());
    }

    /** Package-private để test có thể inject mốc thời gian deterministic. */
    void cleanup(Instant now) {
        lastEmit.entrySet().removeIf(e ->
                Duration.between(e.getValue(), now).compareTo(STALE_THRESHOLD) > 0);
    }

    /** Package-private để test inspect kích thước. */
    int size() {
        return lastEmit.size();
    }

    public record TypingKey(String userId, String dmKey) {}
}
