package com.example.chat.livekit;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 017 — LiveKit media server. {@code wsUrl} là URL client kết nối
 * (prod: wss://&lt;domain&gt;/livekit qua nginx); {@code apiUrl} là URL nội bộ
 * backend gọi RoomService/Twirp. Token vào room TTL ngắn ({@code tokenTtlSeconds},
 * mặc định 120s) — chỉ đủ để join, chống lạm dụng token bị lộ (research R5).
 */
@ConfigurationProperties(prefix = "livekit")
public record LivekitProperties(
        String wsUrl,
        String apiUrl,
        String apiKey,
        String apiSecret,
        int tokenTtlSeconds
) {
    public LivekitProperties {
        if (tokenTtlSeconds <= 0) {
            tokenTtlSeconds = 120;
        }
    }
}
