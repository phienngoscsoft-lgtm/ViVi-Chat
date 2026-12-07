package com.example.chat.notification.voip;

import com.example.chat.notification.voip.ApnsVoipClient.Delivery;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jws;
import io.jsonwebtoken.Jwts;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.spec.ECGenParameterSpec;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("ApnsVoipClient — gửi push VoIP tới APNs")
class ApnsVoipClientTest {

    private static final String KEY_ID = "ABC123DEFG";
    private static final String TEAM_ID = "TEAM123456";
    private static final String BUNDLE_ID = "com.novachat.app";
    private static final String VOIP_TOKEN = "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4";
    private static final String PAYLOAD = "{\"type\":\"call_invite\",\"aps\":{}}";
    private static final Instant RING_DEADLINE = Instant.ofEpochSecond(1_784_275_781L);

    private static final String BAD_DEVICE_TOKEN = "{\"reason\":\"BadDeviceToken\"}";

    /** Một request mà máy chủ APNs giả đã nhận. */
    private record ReceivedPush(String path, String authorization, String topic, String pushType,
                                String priority, String expiration, String body) {}

    /** Máy chủ APNs giả: ghi lại mọi request và trả lời theo kịch bản đã đặt. */
    private static final class FakeApnsServer {
        private final HttpServer server;
        private final List<ReceivedPush> received = new ArrayList<>();
        private int status = 200;
        private String responseBody = "";

        FakeApnsServer() throws IOException {
            server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            server.createContext("/", this::handle);
            server.start();
        }

        void respondWith(int status, String responseBody) {
            this.status = status;
            this.responseBody = responseBody;
        }

        String url() {
            return "http://127.0.0.1:" + server.getAddress().getPort();
        }

        List<ReceivedPush> received() {
            return received;
        }

        void stop() {
            server.stop(0);
        }

        private void handle(HttpExchange exchange) throws IOException {
            var headers = exchange.getRequestHeaders();
            received.add(new ReceivedPush(
                    exchange.getRequestURI().getPath(),
                    headers.getFirst("authorization"),
                    headers.getFirst("apns-topic"),
                    headers.getFirst("apns-push-type"),
                    headers.getFirst("apns-priority"),
                    headers.getFirst("apns-expiration"),
                    new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8)));
            byte[] bytes = responseBody.getBytes(StandardCharsets.UTF_8);
            exchange.sendResponseHeaders(status, bytes.length == 0 ? -1 : bytes.length);
            if (bytes.length > 0) {
                exchange.getResponseBody().write(bytes);
            }
            exchange.close();
        }
    }

    private final ObjectMapper objectMapper = new ObjectMapper();

    private FakeApnsServer production;
    private FakeApnsServer sandbox;
    private KeyPair signingKeyPair;

    @BeforeEach
    void setUp() throws Exception {
        production = new FakeApnsServer();
        sandbox = new FakeApnsServer();
        KeyPairGenerator generator = KeyPairGenerator.getInstance("EC");
        generator.initialize(new ECGenParameterSpec("secp256r1"));
        signingKeyPair = generator.generateKeyPair();
    }

    @AfterEach
    void tearDown() {
        production.stop();
        sandbox.stop();
    }

    /** Dựng nội dung giống hệt một file .p8 thật rồi base64 cả file, đúng cách người vận hành làm. */
    private String p8FileAsBase64() {
        String pkcs8 = Base64.getMimeEncoder(64, "\n".getBytes())
                .encodeToString(signingKeyPair.getPrivate().getEncoded());
        String pem = "-----BEGIN PRIVATE KEY-----\n" + pkcs8 + "\n-----END PRIVATE KEY-----\n";
        return Base64.getEncoder().encodeToString(pem.getBytes(StandardCharsets.UTF_8));
    }

    private ApnsProperties configuredProperties() {
        return new ApnsProperties(p8FileAsBase64(), KEY_ID, TEAM_ID, BUNDLE_ID, false,
                production.url(), sandbox.url());
    }

    private ApnsVoipClient clientWith(ApnsProperties properties) {
        return new ApnsVoipClient(properties, objectMapper, Clock.systemUTC());
    }

    private static Delivery await(java.util.concurrent.CompletableFuture<Delivery> delivery) throws Exception {
        return delivery.get(10, TimeUnit.SECONDS);
    }

    @Nested
    @DisplayName("Cấu hình")
    class Configuration {

        @Test
        @DisplayName("Thiếu APNs Auth Key → tắt, không gọi máy chủ nào")
        void send_notConfigured_isDisabledAndSendsNothing() throws Exception {
            var client = clientWith(new ApnsProperties("", "", "", BUNDLE_ID, false,
                    production.url(), sandbox.url()));

            assertThat(client.isEnabled()).isFalse();
            assertThat(await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE))).isEqualTo(Delivery.FAILED);
            assertThat(production.received()).isEmpty();
        }

        @Test
        @DisplayName("Khoá không phải file .p8 hợp lệ → tắt thay vì làm sập backend")
        void create_malformedKey_isDisabled() {
            var client = clientWith(new ApnsProperties("khong-phai-khoa", KEY_ID, TEAM_ID, BUNDLE_ID, false,
                    production.url(), sandbox.url()));

            assertThat(client.isEnabled()).isFalse();
        }
    }

    @Nested
    @DisplayName("Gửi thành công")
    class Delivered {

        @Test
        @DisplayName("APNs trả 200 → DELIVERED, request đúng đường dẫn và header của push VoIP")
        void send_accepted_usesVoipHeaders() throws Exception {
            var client = clientWith(configuredProperties());

            Delivery delivery = await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            assertThat(delivery).isEqualTo(Delivery.DELIVERED);
            assertThat(production.received()).hasSize(1);
            ReceivedPush push = production.received().get(0);
            assertThat(push.path()).isEqualTo("/3/device/" + VOIP_TOKEN);
            assertThat(push.topic()).as("topic VoIP = bundle id + .voip").isEqualTo("com.novachat.app.voip");
            assertThat(push.pushType()).isEqualTo("voip");
            assertThat(push.priority()).isEqualTo("10");
            assertThat(push.expiration()).isEqualTo("1784275781");
            assertThat(push.body()).isEqualTo(PAYLOAD);
            assertThat(sandbox.received()).as("token hợp lệ ở production thì không thử sandbox").isEmpty();
        }

        @Test
        @DisplayName("Token xác thực là JWT ES256 ký bằng khoá .p8, mang đúng Key ID và Team ID")
        void send_accepted_signsProviderTokenWithAuthKey() throws Exception {
            var client = clientWith(configuredProperties());

            await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            String authorization = production.received().get(0).authorization();
            assertThat(authorization).startsWith("bearer ");
            Jws<Claims> jwt = Jwts.parser().verifyWith(signingKeyPair.getPublic()).build()
                    .parseSignedClaims(authorization.substring("bearer ".length()));
            assertThat(jwt.getHeader().getKeyId()).isEqualTo(KEY_ID);
            assertThat(jwt.getHeader().getAlgorithm()).isEqualTo("ES256");
            assertThat(jwt.getPayload().getIssuer()).isEqualTo(TEAM_ID);
        }

        @Test
        @DisplayName("Hai lần gửi liên tiếp dùng lại cùng một token xác thực (APNs cấm đổi liên tục)")
        void send_twice_reusesProviderToken() throws Exception {
            var client = clientWith(configuredProperties());

            await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));
            await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            assertThat(production.received().get(1).authorization())
                    .isEqualTo(production.received().get(0).authorization());
        }

        @Test
        @DisplayName("Token xác thực quá 50 phút → ký token mới cho lần gửi sau")
        void send_afterRefreshWindow_signsNewProviderToken() throws Exception {
            var clock = new MutableClock(Instant.parse("2026-10-05T10:00:00Z"));
            var client = new ApnsVoipClient(configuredProperties(), objectMapper, clock);

            await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));
            clock.advance(Duration.ofMinutes(51));
            await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            assertThat(production.received().get(1).authorization())
                    .isNotEqualTo(production.received().get(0).authorization());
        }
    }

    @Nested
    @DisplayName("Token của bản cài từ Xcode (sandbox)")
    class SandboxFallback {

        @Test
        @DisplayName("Production báo BadDeviceToken, sandbox nhận → DELIVERED")
        void send_badTokenOnProduction_retriesOnSandbox() throws Exception {
            production.respondWith(400, BAD_DEVICE_TOKEN);
            var client = clientWith(configuredProperties());

            Delivery delivery = await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            assertThat(delivery).isEqualTo(Delivery.DELIVERED);
            assertThat(sandbox.received()).hasSize(1);
            assertThat(sandbox.received().get(0).path()).isEqualTo("/3/device/" + VOIP_TOKEN);
        }

        @Test
        @DisplayName("Cả hai máy chủ đều báo BadDeviceToken → TOKEN_INVALID")
        void send_badTokenOnBoth_returnsTokenInvalid() throws Exception {
            production.respondWith(400, BAD_DEVICE_TOKEN);
            sandbox.respondWith(400, BAD_DEVICE_TOKEN);
            var client = clientWith(configuredProperties());

            assertThat(await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE))).isEqualTo(Delivery.TOKEN_INVALID);
        }

        @Test
        @DisplayName("APNS_SANDBOX=true → thử sandbox trước")
        void send_sandboxPreferred_triesSandboxFirst() throws Exception {
            var properties = new ApnsProperties(p8FileAsBase64(), KEY_ID, TEAM_ID, BUNDLE_ID, true,
                    production.url(), sandbox.url());

            await(clientWith(properties).send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            assertThat(sandbox.received()).hasSize(1);
            assertThat(production.received()).isEmpty();
        }
    }

    @Nested
    @DisplayName("APNs từ chối")
    class Rejected {

        @Test
        @DisplayName("410 Unregistered (app đã gỡ) → TOKEN_INVALID")
        void send_unregistered_returnsTokenInvalid() throws Exception {
            production.respondWith(410, "{\"reason\":\"Unregistered\"}");

            assertThat(await(clientWith(configuredProperties()).send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE)))
                    .isEqualTo(Delivery.TOKEN_INVALID);
        }

        @Test
        @DisplayName("400 DeviceTokenNotForTopic (token của app khác) → TOKEN_INVALID")
        void send_tokenNotForTopic_returnsTokenInvalid() throws Exception {
            production.respondWith(400, "{\"reason\":\"DeviceTokenNotForTopic\"}");

            assertThat(await(clientWith(configuredProperties()).send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE)))
                    .isEqualTo(Delivery.TOKEN_INVALID);
        }

        @Test
        @DisplayName("403 InvalidProviderToken (sai khoá / Team ID) → FAILED, không coi là token chết")
        void send_invalidProviderToken_returnsFailed() throws Exception {
            production.respondWith(403, "{\"reason\":\"InvalidProviderToken\"}");

            assertThat(await(clientWith(configuredProperties()).send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE)))
                    .isEqualTo(Delivery.FAILED);
        }

        @Test
        @DisplayName("403 ExpiredProviderToken → FAILED và lần gửi sau ký token mới")
        void send_expiredProviderToken_signsNewTokenNextTime() throws Exception {
            var clock = new MutableClock(Instant.parse("2026-10-05T10:00:00Z"));
            var client = new ApnsVoipClient(configuredProperties(), objectMapper, clock);
            production.respondWith(403, "{\"reason\":\"ExpiredProviderToken\"}");

            Delivery first = await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));
            // Mốc phát hành nằm trong JWT, tính theo giây: phải sang giây khác thì token mới khác.
            clock.advance(Duration.ofSeconds(1));
            production.respondWith(200, "");
            Delivery second = await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE));

            assertThat(first).isEqualTo(Delivery.FAILED);
            assertThat(second).isEqualTo(Delivery.DELIVERED);
            assertThat(production.received().get(1).authorization())
                    .isNotEqualTo(production.received().get(0).authorization());
        }

        @Test
        @DisplayName("503 từ APNs → FAILED")
        void send_serverError_returnsFailed() throws Exception {
            production.respondWith(503, "{\"reason\":\"ServiceUnavailable\"}");

            assertThat(await(clientWith(configuredProperties()).send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE)))
                    .isEqualTo(Delivery.FAILED);
        }

        @Test
        @DisplayName("Không nối được tới APNs → FAILED, không ném ngoại lệ ra ngoài")
        void send_connectionRefused_returnsFailed() throws Exception {
            var client = clientWith(configuredProperties());
            production.stop();

            assertThat(await(client.send(VOIP_TOKEN, PAYLOAD, RING_DEADLINE))).isEqualTo(Delivery.FAILED);
        }
    }

    /** Đồng hồ chỉnh tay để kiểm vòng đời token xác thực mà không phải chờ thật. */
    private static final class MutableClock extends Clock {
        private Instant now;

        MutableClock(Instant start) {
            this.now = start;
        }

        void advance(Duration duration) {
            now = now.plus(duration);
        }

        @Override
        public Instant instant() {
            return now;
        }

        @Override
        public java.time.ZoneId getZone() {
            return ZoneOffset.UTC;
        }

        @Override
        public Clock withZone(java.time.ZoneId zone) {
            return this;
        }
    }
}
