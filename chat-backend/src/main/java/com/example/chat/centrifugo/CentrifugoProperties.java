package com.example.chat.centrifugo;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "centrifugo")
public record CentrifugoProperties(
        String apiUrl,
        String apiKey,
        String hmacSecret,
        // Theo PHÚT, cố ý ngắn: Centrifugo bản OSS không thu hồi được token, nên người bị
        // đá khỏi nhóm / bị thu hồi phiên vẫn nghe được kênh tới khi token hết hạn. Trước
        // đây 24 giờ (SEC-10); client tự xin token mới qua getToken nên người dùng không thấy gì.
        int tokenTtlMinutes,
        String wsUrl
) {}
