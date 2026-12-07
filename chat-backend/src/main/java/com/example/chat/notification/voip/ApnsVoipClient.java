package com.example.chat.notification.voip;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Component;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Set;
import java.util.concurrent.CompletableFuture;

/**
 * Gửi push VoIP (PushKit) thẳng tới APNs qua HTTP/2.
 *
 * <p>Không biết gì về cuộc gọi hay người dùng: nhận một token VoIP và một payload,
 * trả về kết cục. Ai nhận, nhận gì là việc của {@link VoipPushService}.
 */
@Component
public class ApnsVoipClient {

    private static final Logger log = LoggerFactory.getLogger(ApnsVoipClient.class);

    /** Kết cục của một lần gửi, đủ để nơi gọi quyết định có giữ token hay không. */
    public enum Delivery {
        /** APNs đã nhận. */
        DELIVERED,
        /** Token chết vĩnh viễn (app đã gỡ, hoặc token của app khác) — gửi lại vô ích. */
        TOKEN_INVALID,
        /** Hỏng tạm thời hoặc do cấu hình phía backend — token vẫn có thể còn sống. */
        FAILED
    }

    private static final Duration CONNECT_TIMEOUT = Duration.ofSeconds(5);
    /** Push VoIP chỉ có giá trị trong lúc đổ chuông: quá trần này thì bỏ, không xếp hàng. */
    private static final Duration REQUEST_TIMEOUT = Duration.ofSeconds(10);

    private static final String DEVICE_PATH = "/3/device/";
    private static final String PUSH_TYPE_VOIP = "voip";
    /** 10 = giao ngay. Apple chỉ cho mức này với push VoIP. */
    private static final String PRIORITY_IMMEDIATE = "10";

    private static final int STATUS_OK = 200;
    private static final int STATUS_GONE = 410;

    private static final String REASON_BAD_DEVICE_TOKEN = "BadDeviceToken";
    private static final String REASON_EXPIRED_PROVIDER_TOKEN = "ExpiredProviderToken";
    private static final Set<String> DEAD_TOKEN_REASONS =
            Set.of(REASON_BAD_DEVICE_TOKEN, "DeviceTokenNotForTopic", "Unregistered");

    private final ApnsProperties properties;
    private final ObjectMapper objectMapper;
    private final HttpClient httpClient;
    /** {@code null} khi chưa cấu hình hoặc khoá hỏng — khi đó mọi lời gọi gửi đều bị bỏ. */
    private final ApnsProviderToken providerToken;

    @Autowired
    public ApnsVoipClient(ApnsProperties properties, ObjectMapper objectMapper) {
        this(properties, objectMapper, Clock.systemUTC());
    }

    ApnsVoipClient(ApnsProperties properties, ObjectMapper objectMapper, Clock clock) {
        this.properties = properties;
        this.objectMapper = objectMapper;
        this.httpClient = HttpClient.newBuilder()
                .version(HttpClient.Version.HTTP_2)
                .connectTimeout(CONNECT_TIMEOUT)
                .build();
        this.providerToken = createProviderToken(properties, clock);
    }

    private static ApnsProviderToken createProviderToken(ApnsProperties properties, Clock clock) {
        if (!properties.isConfigured()) {
            log.warn("Chưa cấu hình APNs (APNS_KEY_BASE64 / APNS_KEY_ID / APNS_TEAM_ID) — "
                    + "iPhone sẽ KHÔNG đổ chuông cuộc gọi khi app đã tắt.");
            return null;
        }
        try {
            ApnsProviderToken token = new ApnsProviderToken(properties, clock);
            log.info("Đã bật push VoIP qua APNs: topic={}, máy chủ ưu tiên={}",
                    properties.voipTopic(), properties.sandbox() ? "sandbox" : "production");
            return token;
        } catch (IllegalArgumentException e) {
            // Khoá hỏng không được phép chặn backend khởi động: chat vẫn phải chạy.
            log.error("{} — iPhone sẽ KHÔNG đổ chuông cuộc gọi khi app đã tắt.", e.getMessage());
            return null;
        }
    }

    public boolean isEnabled() {
        return providerToken != null;
    }

    /**
     * @param expiresAt mốc mà sau đó APNs thôi cố giao — push cuộc gọi tới muộn chỉ làm
     *                  máy đổ chuông cho một cuộc đã kết thúc
     */
    public CompletableFuture<Delivery> send(String voipToken, String payloadJson, Instant expiresAt) {
        if (!isEnabled()) {
            return CompletableFuture.completedFuture(Delivery.FAILED);
        }
        return post(properties.primaryUrl(), voipToken, payloadJson, expiresAt)
                .thenCompose(first -> first.hasReason(REASON_BAD_DEVICE_TOKEN)
                        // Token của bản cài từ Xcode chỉ hợp lệ ở sandbox, của bản TestFlight chỉ
                        // hợp lệ ở production, và backend không biết máy đang chạy bản nào. Một
                        // backend phục vụ cả hai loại máy nên phải thử nốt bên còn lại trước
                        // khi kết luận token đã chết.
                        ? post(properties.fallbackUrl(), voipToken, payloadJson, expiresAt)
                        : CompletableFuture.completedFuture(first))
                .thenApply(this::toDelivery)
                .exceptionally(error -> {
                    log.warn("Gửi push VoIP lỗi kết nối tới APNs: {}", error.toString());
                    return Delivery.FAILED;
                });
    }

    private CompletableFuture<ApnsResponse> post(String baseUrl, String voipToken, String payloadJson,
                                                 Instant expiresAt) {
        HttpRequest request = HttpRequest.newBuilder(URI.create(baseUrl + DEVICE_PATH + voipToken))
                .timeout(REQUEST_TIMEOUT)
                .header("authorization", "bearer " + providerToken.current())
                .header("apns-topic", properties.voipTopic())
                .header("apns-push-type", PUSH_TYPE_VOIP)
                .header("apns-priority", PRIORITY_IMMEDIATE)
                .header("apns-expiration", String.valueOf(expiresAt.getEpochSecond()))
                .POST(HttpRequest.BodyPublishers.ofString(payloadJson))
                .build();
        return httpClient.sendAsync(request, HttpResponse.BodyHandlers.ofString())
                .thenApply(response -> new ApnsResponse(response.statusCode(), reasonOf(response.body())));
    }

    private Delivery toDelivery(ApnsResponse response) {
        if (response.status() == STATUS_OK) {
            return Delivery.DELIVERED;
        }
        if (response.status() == STATUS_GONE || response.isDeadToken()) {
            return Delivery.TOKEN_INVALID;
        }
        if (response.hasReason(REASON_EXPIRED_PROVIDER_TOKEN)) {
            providerToken.invalidate();
        }
        // Chỉ ghi mã trạng thái và lý do do APNs trả: không token, không payload (SEC-06).
        log.warn("APNs từ chối push VoIP: status={}, reason={}", response.status(), response.reason());
        return Delivery.FAILED;
    }

    /** APNs trả lỗi dạng {@code {"reason":"BadDeviceToken"}}; thành công thì thân rỗng. */
    private String reasonOf(String body) {
        if (body == null || body.isBlank()) {
            return null;
        }
        try {
            return objectMapper.readTree(body).path("reason").asText(null);
        } catch (Exception e) {
            return null;
        }
    }

    private record ApnsResponse(int status, String reason) {
        boolean hasReason(String expected) {
            return expected.equals(reason);
        }

        boolean isDeadToken() {
            return reason != null && DEAD_TOKEN_REASONS.contains(reason);
        }
    }
}
