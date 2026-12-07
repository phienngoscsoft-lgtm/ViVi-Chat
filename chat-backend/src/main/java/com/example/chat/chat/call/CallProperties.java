package com.example.chat.chat.call;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Feature 017 — Vòng đời cuộc gọi. {@code ringTimeoutSeconds}: quá hạn không ai
 * nhận → missed (FR-005). {@code maxParticipants}: trần người trong một cuộc gọi
 * (FR-016). {@code reconnectGraceSeconds}: thời gian chờ participant rớt kết nối
 * quay lại trước khi coi như rời hẳn (FR-012).
 */
@ConfigurationProperties(prefix = "app.call")
public record CallProperties(
        int ringTimeoutSeconds,
        int maxParticipants,
        int reconnectGraceSeconds
) {
    public CallProperties {
        if (ringTimeoutSeconds <= 0) {
            ringTimeoutSeconds = 60;
        }
        if (maxParticipants <= 0) {
            maxParticipants = 8;
        }
        if (reconnectGraceSeconds <= 0) {
            reconnectGraceSeconds = 30;
        }
    }
}
