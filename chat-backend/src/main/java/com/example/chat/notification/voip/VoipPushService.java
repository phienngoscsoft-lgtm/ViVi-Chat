package com.example.chat.notification.voip;

import com.example.chat.notification.DeviceTokenService;
import com.example.chat.notification.voip.ApnsVoipClient.Delivery;
import com.example.chat.user.AccountStatusCache;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Đẩy push VoIP tới mọi iPhone của một người dùng.
 *
 * <p>Tồn tại song song với {@code PushNotificationService} (FCM) vì iOS chỉ đánh thức
 * một app đã tắt để đổ chuông khi push đi qua kênh VoIP, mà kênh đó FCM không chuyển.
 * Mỗi push VoIP buộc iPhone hiện màn hình cuộc gọi đến, nên chỉ dùng cho lời mời gọi.
 */
@Service
public class VoipPushService {

    private static final Logger log = LoggerFactory.getLogger(VoipPushService.class);

    /** Khoá bắt buộc của mọi payload APNs. Push VoIP không hiển thị gì nên để rỗng. */
    private static final String APS_KEY = "aps";

    private final ApnsVoipClient apnsVoipClient;
    private final DeviceTokenService deviceTokenService;
    private final AccountStatusCache accountStatusCache;
    private final ObjectMapper objectMapper;

    public VoipPushService(ApnsVoipClient apnsVoipClient,
                           DeviceTokenService deviceTokenService,
                           AccountStatusCache accountStatusCache,
                           ObjectMapper objectMapper) {
        this.apnsVoipClient = apnsVoipClient;
        this.deviceTokenService = deviceTokenService;
        this.accountStatusCache = accountStatusCache;
        this.objectMapper = objectMapper;
    }

    /** Backend đã được cấu hình APNs chưa. Chưa thì iPhone chỉ đổ chuông khi app đang mở. */
    public boolean isEnabled() {
        return apnsVoipClient.isEnabled();
    }

    /**
     * Gửi không chờ phản hồi: lời mời gọi phải rời backend ngay, kết quả từng máy được
     * xử lý khi APNs trả lời.
     *
     * @param expiresAt mốc mà sau đó push không còn ý nghĩa (hết giờ đổ chuông)
     */
    public void sendToUser(String recipientId, Map<String, String> payload, Instant expiresAt) {
        if (!isEnabled()) {
            return;
        }
        // Cùng lý do với push FCM: tài khoản bị khoá không mở được app.
        if (accountStatusCache.isDeactivated(recipientId)) {
            log.info("userId={} đang bị khoá — bỏ push VoIP", recipientId);
            return;
        }
        List<String> voipTokens = deviceTokenService.getVoipTokensForUser(recipientId);
        if (voipTokens.isEmpty()) {
            return;
        }

        String payloadJson = toApnsJson(payload);
        if (payloadJson == null) {
            return;
        }
        // Ranh giới để truy "vì sao iPhone không đổ chuông": đã đẩy sang APNs hay chưa.
        log.info("Gửi push VoIP type={} tới userId={} ({} iPhone)",
                payload.get("type"), recipientId, voipTokens.size());
        for (String voipToken : voipTokens) {
            apnsVoipClient.send(voipToken, payloadJson, expiresAt)
                    .thenAccept(delivery -> forgetTokenIfDead(voipToken, delivery));
        }
    }

    private void forgetTokenIfDead(String voipToken, Delivery delivery) {
        if (delivery != Delivery.TOKEN_INVALID) {
            return;
        }
        try {
            deviceTokenService.removeInvalidVoipToken(voipToken);
        } catch (Exception e) {
            // Chạy trên luồng của HTTP client, không có ai bắt hộ: lỗi DB ở đây chỉ làm
            // token chết sống thêm một lần gửi.
            log.warn("Không gỡ được token VoIP đã chết: {}", e.getMessage());
        }
    }

    private String toApnsJson(Map<String, String> payload) {
        Map<String, Object> body = new HashMap<>(payload);
        body.put(APS_KEY, Map.of());
        try {
            return objectMapper.writeValueAsString(body);
        } catch (JsonProcessingException e) {
            log.error("Không dựng được payload push VoIP type={}", payload.get("type"));
            return null;
        }
    }
}
