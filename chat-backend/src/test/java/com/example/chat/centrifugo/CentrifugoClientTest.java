package com.example.chat.centrifugo;

import io.github.resilience4j.circuitbreaker.CallNotPermittedException;
import io.github.resilience4j.circuitbreaker.CircuitBreaker;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import reactor.core.publisher.Mono;
import reactor.netty.DisposableServer;
import reactor.netty.http.server.HttpServer;
import reactor.test.StepVerifier;

import java.time.Duration;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("CentrifugoClient - Tích hợp Timeout, Retry và Circuit Breaker")
class CentrifugoClientTest {

    private DisposableServer mockServer;
    private CentrifugoClient client;
    private AtomicInteger requestCounter;
    private int responseStatusCode;
    private boolean closeConnectionAbruptly;

    @BeforeEach
    void setUp() {
        requestCounter = new AtomicInteger(0);
        responseStatusCode = 200;
        closeConnectionAbruptly = false;

        // Khởi chạy HttpServer giả lập Centrifugo API
        mockServer = HttpServer.create()
                .port(0)
                .handle((req, res) -> {
                    requestCounter.incrementAndGet();
                    if (closeConnectionAbruptly) {
                        return res.withConnection(conn -> conn.channel().close()).then();
                    }
                    if (responseStatusCode != 200) {
                        return res.status(responseStatusCode)
                                .header("Connection", "close")
                                .sendString(Mono.just("Internal Server Error")).then();
                    }
                    return res.status(200)
                            .header("Content-Type", "application/json")
                            .header("Connection", "close")
                            .sendString(Mono.just("{\"ok\":true}"))
                            .then();
                })
                .bindNow();

        CentrifugoProperties properties = new CentrifugoProperties(
                "http://localhost:" + mockServer.port(),
                "test-api-key",
                "test-hmac-secret",
                24,
                "ws://localhost:8000/connection/websocket"
        );
        client = new CentrifugoClient(properties);
    }

    @AfterEach
    void tearDown() {
        if (mockServer != null) {
            mockServer.disposeNow();
        }
    }

    @Test
    @DisplayName("Publish thành công khi Centrifugo phản hồi bình thường → trả về kết quả")
    void shouldPublishSuccessfully_whenCentrifugoRespondsNormally() {
        // given
        String channel = "test-channel";
        Map<String, Object> data = Map.of("message", "hello");

        // when
        Mono<Map> resultMono = client.publish(channel, data);

        // then
        StepVerifier.create(resultMono)
                .assertNext(resp -> {
                    assertThat(resp).isNotNull();
                    assertThat(resp.get("ok")).isEqualTo(true);
                })
                .verifyComplete();

        assertThat(requestCounter.get()).isEqualTo(1);
        assertThat(client.getCircuitBreaker().getState()).isEqualTo(CircuitBreaker.State.CLOSED);
    }

    @Test
    @DisplayName("Retry hoạt động khi gặp lỗi mạng tạm thời → tự động thử lại")
    void shouldRetry_whenTransientNetworkErrorOccurs() {
        // given
        String channel = "test-channel";
        Map<String, Object> data = Map.of("message", "hello");
        closeConnectionAbruptly = true; // Giả lập đóng kết nối đột ngột để gây ra IOException

        // when
        Mono<Map> resultMono = client.publish(channel, data);

        // then
        StepVerifier.create(resultMono)
                .expectError()
                .verify();

        // Phải gọi 4 lần: 1 lần gọi ban đầu + 3 lần retry
        assertThat(requestCounter.get()).isEqualTo(4);
    }

    @Test
    @DisplayName("Timeout hoạt động khi server phản hồi quá chậm → throw TimeoutException")
    void shouldThrowTimeout_whenServerResponseIsTooSlow() {
        // given
        String channel = "test-channel";
        Map<String, Object> data = Map.of("message", "hello");

        // Cấu hình một server giả lập chạy cực chậm (không phản hồi)
        mockServer.disposeNow();
        mockServer = HttpServer.create()
                .port(0)
                .handle((req, res) -> {
                    requestCounter.incrementAndGet();
                    return Mono.delay(Duration.ofSeconds(5)).then(); // response timeout là 2s, delay 5s
                })
                .bindNow();

        CentrifugoProperties properties = new CentrifugoProperties(
                "http://localhost:" + mockServer.port(),
                "test-api-key",
                "test-hmac-secret",
                24,
                "ws://localhost:8000/connection/websocket"
        );
        client = new CentrifugoClient(properties);

        // when
        Mono<Map> resultMono = client.publish(channel, data);

        // then
        StepVerifier.create(resultMono)
                .expectError() // TimeoutException hoặc error liên quan tới ReadTimeout
                .verify();
    }

    @Test
    @DisplayName("Circuit Breaker chuyển sang OPEN khi có quá nhiều lỗi liên tiếp → fail-fast không gọi tới server")
    void shouldOpenCircuitBreaker_whenTooManyFailuresOccur() {
        // given
        String channel = "test-channel";
        Map<String, Object> data = Map.of("message", "hello");
        closeConnectionAbruptly = true; // Gây ra lỗi kết nối liên tục để kích hoạt Circuit Breaker

        // when / then: Gọi liên tục 5 lần (minimumNumberOfCalls) để đẩy Circuit Breaker sang OPEN
        // Mỗi lần gọi sẽ retry 3 lần, gây ra nhiều lỗi kết nối.
        for (int i = 0; i < 5; i++) {
            Mono<Map> resultMono = client.publish(channel, data);
            StepVerifier.create(resultMono)
                    .expectError()
                    .verify();
        }

        // Kiểm tra xem Circuit Breaker đã chuyển sang trạng thái OPEN chưa
        assertThat(client.getCircuitBreaker().getState()).isEqualTo(CircuitBreaker.State.OPEN);

        // Lần gọi tiếp theo sẽ thất bại ngay lập tức mà không tới server
        int requestsBeforeNextCall = requestCounter.get();
        Mono<Map> nextCallMono = client.publish(channel, data);

        StepVerifier.create(nextCallMono)
                .expectError(CallNotPermittedException.class)
                .verify();

        // Đảm bảo không có request nào mới gửi tới server ở lần gọi này
        assertThat(requestCounter.get()).isEqualTo(requestsBeforeNextCall);
    }

    @Test
    @DisplayName("Ngắt kết nối khi thu hồi phiên → gửi mã 3014 để client bỏ token cache và xin token mới")
    void disconnect_sendsStateInvalidatedCode_soClientMustFetchNewToken() {
        // given — server giả chụp lại thân request
        AtomicReference<String> capturedBody = new AtomicReference<>();
        DisposableServer capturingServer = HttpServer.create()
                .port(0)
                .handle((req, res) -> req.receive().aggregate().asString()
                        .doOnNext(capturedBody::set)
                        .then(res.status(200)
                                .header("Content-Type", "application/json")
                                .sendString(Mono.just("{\"result\":{}}"))
                                .then()))
                .bindNow();
        try {
            CentrifugoClient capturingClient = new CentrifugoClient(new CentrifugoProperties(
                    "http://localhost:" + capturingServer.port(), "test-api-key", "test-hmac-secret",
                    24, "ws://localhost:8000/connection/websocket"));

            // when
            StepVerifier.create(capturingClient.disconnect("u_alice"))
                    .expectNextCount(1)
                    .verifyComplete();

            // then
            assertThat(capturedBody.get())
                    .contains("\"user\":\"u_alice\"")
                    .as("mã khác 3014 thì centrifuge-dart nối lại bằng token cũ đang cache và socket sống lại")
                    .contains("\"code\":3014");
        } finally {
            capturingServer.disposeNow();
        }
    }

    @Test
    @DisplayName("SEC-10: Cắt đăng ký kênh → gọi /api/unsubscribe với đúng user và channel")
    void unsubscribe_sendsUserAndChannel() {
        // given — server giả chụp lại đường dẫn + thân request
        AtomicReference<String> capturedPath = new AtomicReference<>();
        AtomicReference<String> capturedBody = new AtomicReference<>();
        DisposableServer capturingServer = HttpServer.create()
                .port(0)
                .handle((req, res) -> {
                    capturedPath.set(req.uri());
                    return req.receive().aggregate().asString()
                            .doOnNext(capturedBody::set)
                            .then(res.status(200)
                                    .header("Content-Type", "application/json")
                                    .sendString(Mono.just("{\"result\":{}}"))
                                    .then());
                })
                .bindNow();
        try {
            CentrifugoClient capturingClient = new CentrifugoClient(new CentrifugoProperties(
                    "http://localhost:" + capturingServer.port(), "test-api-key", "test-hmac-secret",
                    15, "ws://localhost:8000/connection/websocket"));

            // when
            StepVerifier.create(capturingClient.unsubscribe("u_bob", "chat:room:c_1"))
                    .expectNextCount(1)
                    .verifyComplete();

            // then
            assertThat(capturedPath.get()).isEqualTo("/api/unsubscribe");
            assertThat(capturedBody.get())
                    .contains("\"user\":\"u_bob\"")
                    .contains("\"channel\":\"chat:room:c_1\"");
        } finally {
            capturingServer.disposeNow();
        }
    }
}
