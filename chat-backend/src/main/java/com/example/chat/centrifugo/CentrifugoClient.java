package com.example.chat.centrifugo;

import io.github.resilience4j.circuitbreaker.CircuitBreaker;
import io.github.resilience4j.circuitbreaker.CircuitBreakerConfig;
import io.github.resilience4j.reactor.circuitbreaker.operator.CircuitBreakerOperator;
import io.netty.channel.ChannelOption;
import io.netty.handler.timeout.ReadTimeoutHandler;
import io.netty.handler.timeout.WriteTimeoutHandler;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.MediaType;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.reactive.function.client.WebClientRequestException;
import reactor.core.publisher.Mono;
import reactor.netty.http.client.HttpClient;
import reactor.util.retry.Retry;

import java.io.IOException;
import java.time.Duration;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

@Component
public class CentrifugoClient {

    private static final Logger log = LoggerFactory.getLogger(CentrifugoClient.class);

    /**
     * Mã ngắt kết nối gửi khi mọi phiên của một người dùng bị thu hồi — xem
     * {@link #disconnect(String)}. 3014 là mã "trạng thái kết nối hết hiệu lực" mà
     * client Centrifugo hiểu sẵn.
     */
    static final int SESSION_INVALIDATED_DISCONNECT_CODE = 3014;

    /** Feature 036 — kênh riêng theo người dùng; sự có mặt ở đây nghĩa là đang mở ứng dụng. */
    static final String SYSTEM_CHANNEL_PREFIX = "system:";
    private static final String SYSTEM_CHANNEL_PATTERN = SYSTEM_CHANNEL_PREFIX + "*";

    private final WebClient webClient;
    private final CircuitBreaker circuitBreaker;

    public CentrifugoClient(CentrifugoProperties props) {
        HttpClient httpClient = HttpClient.create()
                .option(ChannelOption.CONNECT_TIMEOUT_MILLIS, 1000) // 1s connection timeout
                .responseTimeout(Duration.ofSeconds(2)) // 2s response timeout
                .doOnConnected(conn -> conn
                        .addHandlerLast(new ReadTimeoutHandler(2, TimeUnit.SECONDS))
                        .addHandlerLast(new WriteTimeoutHandler(2, TimeUnit.SECONDS)));

        this.webClient = WebClient.builder()
                .baseUrl(props.apiUrl())
                .clientConnector(new ReactorClientHttpConnector(httpClient))
                .defaultHeader("X-API-Key", props.apiKey())
                .defaultHeader("Content-Type", MediaType.APPLICATION_JSON_VALUE)
                .build();

        CircuitBreakerConfig circuitBreakerConfig = CircuitBreakerConfig.custom()
                .failureRateThreshold(50) // Open circuit if 50% of requests fail
                .waitDurationInOpenState(Duration.ofSeconds(10)) // Wait 10s in OPEN state
                .slidingWindowSize(10)
                .minimumNumberOfCalls(5)
                .build();
        this.circuitBreaker = CircuitBreaker.of("centrifugoClient", circuitBreakerConfig);
    }

    public Mono<Map> publish(String channel, Object data) {
        return webClient.post()
                .uri("/api/publish")
                .bodyValue(Map.of("channel", channel, "data", data))
                .retrieve()
                .bodyToMono(Map.class)
                .flatMap(resp -> {
                    // Centrifugo trả HTTP 200 ngay cả khi publish lỗi (sai API key,
                    // namespace bị cấm, ...) — chi tiết nằm trong field `error` của body.
                    Object err = resp == null ? null : resp.get("error");
                    if (err != null) {
                        log.error("Centrifugo publish failed channel={} error={}", channel, err);
                        return Mono.error(new IllegalStateException("Centrifugo publish error: " + err));
                    }
                    return Mono.just(resp);
                })
                .retryWhen(Retry.backoff(3, Duration.ofMillis(100))
                        .maxBackoff(Duration.ofSeconds(1))
                        .filter(this::isTransientError))
                .transformDeferred(CircuitBreakerOperator.of(circuitBreaker))
                .doOnError(e -> log.error("Centrifugo publish request to channel={} failed: {}",
                        channel, e.getMessage()));
    }

    /**
     * Cắt mọi subscription hiện có của {@code userId} vào {@code channel} (Server API
     * {@code unsubscribe}).
     *
     * <p>Dùng khi người dùng mất quyền nghe một kênh (bị đá / bị chặn khỏi nhóm, rời
     * nhóm). Token kênh vẫn còn hạn nên Centrifugo không tự cắt: app chính chủ tự huỷ
     * khi nhận {@code room.kicked}, nhưng client đã sửa đổi thì cứ nghe tiếp (SEC-10).
     * Muốn đăng ký lại, client phải xin token kênh mới — và bị backend từ chối.
     */
    public Mono<Map> unsubscribe(String userId, String channel) {
        return webClient.post()
                .uri("/api/unsubscribe")
                .bodyValue(Map.of("user", userId, "channel", channel))
                .retrieve()
                .bodyToMono(Map.class)
                .flatMap(resp -> {
                    Object err = resp == null ? null : resp.get("error");
                    if (err != null) {
                        return Mono.error(new IllegalStateException("Centrifugo unsubscribe error: " + err));
                    }
                    return Mono.just(resp);
                })
                .retryWhen(Retry.backoff(3, Duration.ofMillis(100))
                        .maxBackoff(Duration.ofSeconds(1))
                        .filter(this::isTransientError))
                .transformDeferred(CircuitBreakerOperator.of(circuitBreaker))
                .doOnError(e -> log.error("Centrifugo unsubscribe userId={} channel={} failed: {}",
                        userId, channel, e.getMessage()));
    }

    /**
     * Ngắt mọi kết nối realtime hiện có của một người dùng (Server API {@code disconnect}).
     *
     * <p>Dùng khi mọi phiên của người dùng bị thu hồi (khoá tài khoản, đổi hoặc đặt
     * lại mật khẩu): chặn được HTTP thôi chưa đủ, socket đã mở vẫn tiếp tục nhận tin
     * nhắn cho tới khi token kết nối hết hạn (24 giờ).
     *
     * <p>Vì sao {@link #SESSION_INVALIDATED_DISCONNECT_CODE} (3014) mà không phải một
     * mã tự đặt: client {@code centrifuge-dart} tự nối lại với mọi mã dưới 3500 và cả
     * dải 4000–4499 — bằng chính token kết nối đang cache, nên socket sống lại ngay như
     * chưa hề bị ngắt. Riêng 3014, client bỏ token đã cache (của cả kết nối lẫn từng
     * kênh) rồi mới nối lại, tức là phải xin token mới từ backend:
     * <ul>
     *   <li>máy bị thu hồi nhận 403 ở bước đó, và chính lỗi ấy đưa app về màn đăng
     *       nhập;</li>
     *   <li>máy vừa tự đổi mật khẩu (cũng bị ngắt, vì Centrifugo ngắt theo người dùng)
     *       xin được token mới bằng phiên mới và nối lại êm.</li>
     * </ul>
     * Một mã "chấm dứt hẳn" (4500–4999) cũng chặn được máy bị thu hồi, nhưng sẽ bỏ
     * luôn máy vừa đổi mật khẩu trong trạng thái mất realtime.
     */
    public Mono<Map> disconnect(String userId) {
        return webClient.post()
                .uri("/api/disconnect")
                .bodyValue(Map.of(
                        "user", userId,
                        "disconnect", Map.of(
                                "code", SESSION_INVALIDATED_DISCONNECT_CODE,
                                "reason", "session invalidated")))
                .retrieve()
                .bodyToMono(Map.class)
                .flatMap(resp -> {
                    Object err = resp == null ? null : resp.get("error");
                    if (err != null) {
                        log.error("Centrifugo disconnect failed userId={} error={}", userId, err);
                        return Mono.error(new IllegalStateException("Centrifugo disconnect error: " + err));
                    }
                    return Mono.just(resp);
                })
                .retryWhen(Retry.backoff(3, Duration.ofMillis(100))
                        .maxBackoff(Duration.ofSeconds(1))
                        .filter(this::isTransientError))
                .transformDeferred(CircuitBreakerOperator.of(circuitBreaker))
                .doOnError(e -> log.error("Centrifugo disconnect request for userId={} failed: {}",
                        userId, e.getMessage()));
    }

    public Mono<Map> presence(String channel) {
        return webClient.post()
                .uri("/api/presence")
                .bodyValue(Map.of("channel", channel))
                .retrieve()
                .bodyToMono(Map.class)
                .flatMap(resp -> {
                    Object err = resp == null ? null : resp.get("error");
                    if (err != null) {
                        log.error("Centrifugo presence query failed channel={} error={}", channel, err);
                        return Mono.error(new IllegalStateException("Centrifugo presence error: " + err));
                    }
                    return Mono.just(resp);
                })
                .retryWhen(Retry.backoff(3, Duration.ofMillis(100))
                        .maxBackoff(Duration.ofSeconds(1))
                        .filter(this::isTransientError))
                .transformDeferred(CircuitBreakerOperator.of(circuitBreaker))
                .doOnError(e -> log.error("Centrifugo presence request for channel={} failed: {}",
                        channel, e.getMessage()));
    }

    /**
     * Feature 036 — Danh sách kênh đang có người đăng ký, lọc theo mẫu glob.
     *
     * <p>Centrifugo trả lời bằng cách duyệt hub cục bộ của từng node rồi gộp lại
     * (survey), nên hoạt động với cả Redis engine và không cần đổi cấu hình.
     */
    public Mono<Map> channels(String pattern) {
        return webClient.post()
                .uri("/api/channels")
                .bodyValue(Map.of("pattern", pattern))
                .retrieve()
                .bodyToMono(Map.class)
                .flatMap(resp -> {
                    Object err = resp == null ? null : resp.get("error");
                    if (err != null) {
                        log.error("Centrifugo channels query failed pattern={} error={}", pattern, err);
                        return Mono.error(new IllegalStateException("Centrifugo channels error: " + err));
                    }
                    return Mono.just(resp);
                })
                .retryWhen(Retry.backoff(3, Duration.ofMillis(100))
                        .maxBackoff(Duration.ofSeconds(1))
                        .filter(this::isTransientError))
                .transformDeferred(CircuitBreakerOperator.of(circuitBreaker))
                .doOnError(e -> log.error("Centrifugo channels request for pattern={} failed: {}",
                        pattern, e.getMessage()));
    }

    /**
     * Feature 036 — Tập userId đang mở ứng dụng, lấy bằng MỘT lệnh duy nhất.
     *
     * <p>Mỗi client đăng ký kênh {@code system:<userId>} ngay khi kết nối, bất kể
     * họ đang mở hội thoại nào — nên sự có mặt trên kênh đó là chỉ báo online tin
     * cậy, không phụ thuộc danh sách hội thoại của từng máy. Một người mở ứng dụng
     * ở nhiều thiết bị vẫn chỉ ứng với một kênh, nên đóng bớt một thiết bị không
     * làm họ biến mất khỏi danh sách này.
     */
    public Mono<Set<String>> onlineUserIds() {
        return channels(SYSTEM_CHANNEL_PATTERN)
                .map(CentrifugoClient::extractUserIdsFromSystemChannels);
    }

    @SuppressWarnings("unchecked")
    private static Set<String> extractUserIdsFromSystemChannels(Map response) {
        Object result = response == null ? null : response.get("result");
        if (!(result instanceof Map<?, ?> resultMap)) {
            return Set.of();
        }
        Object channels = resultMap.get("channels");
        if (!(channels instanceof Map<?, ?> channelsMap)) {
            return Set.of();
        }
        Set<String> userIds = new HashSet<>(channelsMap.size());
        for (Object channelName : channelsMap.keySet()) {
            String userId = userIdFromSystemChannel(String.valueOf(channelName));
            if (userId != null) {
                userIds.add(userId);
            }
        }
        return userIds;
    }

    /** {@code system:u_01K8A} → {@code u_01K8A}; tên kênh dị dạng trả null. */
    static String userIdFromSystemChannel(String channelName) {
        if (channelName == null || !channelName.startsWith(SYSTEM_CHANNEL_PREFIX)) {
            return null;
        }
        String userId = channelName.substring(SYSTEM_CHANNEL_PREFIX.length());
        return userId.isBlank() ? null : userId;
    }

    public Mono<Boolean> isChannelActive(String channel) {
        return presence(channel)
                .map(resp -> {
                    if (resp == null) return false;
                    Map result = (Map) resp.get("result");
                    if (result == null) return false;
                    Map presenceMap = (Map) result.get("presence");
                    return presenceMap != null && !presenceMap.isEmpty();
                })
                .onErrorReturn(false);
    }

    /**
     * Máy chủ realtime có đang trả lời không — dùng cho endpoint sức khoẻ.
     *
     * <p>Cố tình KHÔNG đi qua retry và circuit breaker: câu hỏi ở đây là "ngay
     * lúc này Centrifugo còn sống không", nên một lần thử duy nhất mới trả lời
     * đúng. Đi qua circuit breaker sẽ báo hỏng suốt thời gian mạch còn mở dù
     * Centrifugo đã hồi phục.
     */
    public Mono<Boolean> isReachable() {
        return webClient.post()
                .uri("/api/info")
                .bodyValue(Map.of())
                .retrieve()
                .bodyToMono(Map.class)
                .map(resp -> resp != null && resp.get("error") == null)
                .onErrorResume(e -> {
                    log.warn("Centrifugo không phản hồi khi kiểm tra sức khoẻ: {}", e.getMessage());
                    return Mono.just(false);
                });
    }

    private boolean isTransientError(Throwable throwable) {
        return throwable instanceof IOException
                || throwable instanceof TimeoutException
                || throwable instanceof WebClientRequestException
                || (throwable.getCause() != null && isTransientError(throwable.getCause()));
    }

    // Expose CircuitBreaker for testing purposes
    public CircuitBreaker getCircuitBreaker() {
        return this.circuitBreaker;
    }
}
