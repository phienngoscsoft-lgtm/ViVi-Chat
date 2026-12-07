package com.example.chat.common.ratelimit;

import java.time.Instant;
import java.time.Duration;

public class TokenBucket {
    private final double capacity;
    private final double refillRatePerSecond;
    private double tokens;
    private Instant lastRefillTime;
    private Instant lastAccessTime;

    public TokenBucket(double capacity, double refillTokens, double refillSeconds) {
        this.capacity = capacity;
        this.refillRatePerSecond = refillTokens / refillSeconds;
        this.tokens = capacity;
        this.lastRefillTime = Instant.now();
        this.lastAccessTime = Instant.now();
    }

    public synchronized boolean tryAcquire(Instant now) {
        this.lastAccessTime = now;
        refill(now);
        if (tokens >= 1.0) {
            tokens -= 1.0;
            return true;
        }
        return false;
    }

    private void refill(Instant now) {
        long elapsedNanos = Duration.between(lastRefillTime, now).toNanos();
        if (elapsedNanos <= 0) return;

        double elapsedSeconds = elapsedNanos / 1_000_000_000.0;
        double tokensToAdd = elapsedSeconds * refillRatePerSecond;
        if (tokensToAdd > 0) {
            tokens = Math.min(capacity, tokens + tokensToAdd);
            lastRefillTime = now;
        }
    }

    public synchronized Instant getLastAccessTime() {
        return lastAccessTime;
    }

    // Dành cho unit test
    public synchronized double getTokens() {
        return tokens;
    }
}
