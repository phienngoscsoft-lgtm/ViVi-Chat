package com.example.chat.config;

import com.example.chat.centrifugo.CentrifugoProperties;
import com.example.chat.livekit.LivekitProperties;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.util.LinkedHashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Kiểm chứng logic phát hiện secret "chưa cấu hình" của {@link SecretsGuard}.
 * FR/SEC-05: production không được chạy với secret rỗng hoặc placeholder dev đã commit.
 */
@DisplayName("SecretsGuard — phát hiện secret chưa cấu hình")
class SecretsGuardTest {

    private Map<String, String> secrets(String jwt, String hmac) {
        Map<String, String> map = new LinkedHashMap<>();
        map.put("APP_JWT_SECRET", jwt);
        map.put("CENTRIFUGO_HMAC_SECRET", hmac);
        return map;
    }

    @Nested
    @DisplayName("Cấu hình hợp lệ")
    class Valid {

        @Test
        @DisplayName("Mọi secret là giá trị bí mật thật → không có vi phạm")
        void findUnconfiguredSecrets_allRealSecrets_returnsEmpty() {
            // given — secret thật, khác mọi placeholder dev
            var configured = secrets(
                    "a-real-production-jwt-secret-value-64-bytes-long-xxxxxxxxxxxxxxxx",
                    "a-real-production-centrifugo-hmac-secret-64-bytes-long-yyyyyyyyyy");

            // when
            var violations = SecretsGuard.findUnconfiguredSecrets(configured);

            // then
            assertThat(violations).isEmpty();
        }
    }

    @Nested
    @DisplayName("Secret rỗng / thiếu")
    class BlankOrMissing {

        @Test
        @DisplayName("Secret null → báo vi phạm đúng tên biến")
        void findUnconfiguredSecrets_nullValue_flagsEnvName() {
            var config = secrets(null, "a-real-hmac-secret-value-not-a-placeholder-000000");

            var violations = SecretsGuard.findUnconfiguredSecrets(config);

            assertThat(violations).containsExactly("APP_JWT_SECRET");
        }

        @Test
        @DisplayName("Secret rỗng / chỉ khoảng trắng → báo vi phạm")
        void findUnconfiguredSecrets_blankValue_flagsEnvName() {
            var config = secrets("a-real-jwt-secret-value-not-a-placeholder-00000000", "   ");

            var violations = SecretsGuard.findUnconfiguredSecrets(config);

            assertThat(violations).containsExactly("CENTRIFUGO_HMAC_SECRET");
        }
    }

    @Nested
    @DisplayName("Placeholder dev đã commit")
    class CommittedPlaceholder {

        @Test
        @DisplayName("JWT còn dùng placeholder dev → báo vi phạm")
        void findUnconfiguredSecrets_devJwtPlaceholder_isFlagged() {
            var config = secrets(
                    "dev-only-secret-please-change-min-32bytes",
                    "a-real-hmac-secret-value-not-a-placeholder-000000");

            var violations = SecretsGuard.findUnconfiguredSecrets(config);

            assertThat(violations).containsExactly("APP_JWT_SECRET");
        }

        @Test
        @DisplayName("admin123 → báo vi phạm")
        void findUnconfiguredSecrets_defaultAdminPassword_isFlagged() {
            Map<String, String> config = new LinkedHashMap<>();
            config.put("APP_ADMIN_PASSWORD", "admin123");

            var violations = SecretsGuard.findUnconfiguredSecrets(config);

            assertThat(violations).containsExactly("APP_ADMIN_PASSWORD");
        }

        @Test
        @DisplayName("Placeholder có khoảng trắng thừa vẫn bị bắt (so khớp sau trim)")
        void findUnconfiguredSecrets_placeholderWithSurroundingSpaces_isFlagged() {
            var config = secrets(
                    "  dev-only-secret-please-change-min-32bytes  ",
                    "a-real-hmac-secret-value-not-a-placeholder-000000");

            var violations = SecretsGuard.findUnconfiguredSecrets(config);

            assertThat(violations).containsExactly("APP_JWT_SECRET");
        }
    }

    @Nested
    @DisplayName("Wiring — constructor ở profile prod")
    class Wiring {

        private AppProperties appPropsWithJwtSecret(String jwtSecret) {
            var jwt = new AppProperties.Jwt(jwtSecret, 15, 30, 5);
            return new AppProperties(jwt, null,
                    AppProperties.defaultMessageActions(), AppProperties.defaultTyping(),
                    null, new AppProperties.ReadReceipts(50));
        }

        private LivekitProperties livekitPropsWithSecret(String apiSecret) {
            return new LivekitProperties(
                    "wss://x/livekit", "http://livekit:7880", "app-chat-key", apiSecret, 120);
        }

        @Test
        @DisplayName("JWT secret còn placeholder → constructor ném IllegalStateException nêu APP_JWT_SECRET")
        void constructor_placeholderJwtSecret_throwsNamingEnvVar() {
            var appProps = appPropsWithJwtSecret("dev-only-secret-please-change-min-32bytes");
            var centrifugo = new CentrifugoProperties(
                    "http://localhost:8000", "a-real-api-key-000", "a-real-hmac-secret-000", 24, "ws://x");
            var livekit = livekitPropsWithSecret("a-real-livekit-secret-not-a-placeholder-000000");

            assertThatThrownBy(() -> new SecretsGuard(appProps, centrifugo, livekit, "real-admin-pwd", "real-reg-secret"))
                    .isInstanceOf(IllegalStateException.class)
                    .hasMessageContaining("APP_JWT_SECRET");
        }

        @Test
        @DisplayName("LiveKit secret còn placeholder dev → constructor ném lỗi nêu LIVEKIT_API_SECRET")
        void constructor_placeholderLivekitSecret_throwsNamingEnvVar() {
            var appProps = appPropsWithJwtSecret("a-real-production-jwt-secret-64-bytes-long-000000000000000000");
            var centrifugo = new CentrifugoProperties(
                    "http://localhost:8000", "a-real-api-key-000", "a-real-hmac-secret-000", 24, "ws://x");
            var livekit = livekitPropsWithSecret("dev-only-livekit-secret-please-change-min-32bytes");

            assertThatThrownBy(() -> new SecretsGuard(appProps, centrifugo, livekit, "real-admin-pwd", "real-reg-secret"))
                    .isInstanceOf(IllegalStateException.class)
                    .hasMessageContaining("LIVEKIT_API_SECRET");
        }

        @Test
        @DisplayName("Mọi secret là giá trị thật → constructor khởi tạo bình thường")
        void constructor_allRealSecrets_doesNotThrow() {
            var appProps = appPropsWithJwtSecret("a-real-production-jwt-secret-64-bytes-long-000000000000000000");
            var centrifugo = new CentrifugoProperties(
                    "http://localhost:8000", "a-real-api-key-000", "a-real-hmac-secret-000", 24, "ws://x");
            var livekit = livekitPropsWithSecret("a-real-livekit-secret-not-a-placeholder-000000");

            assertThatCode(() -> new SecretsGuard(appProps, centrifugo, livekit, "real-admin-pwd", "real-reg-secret"))
                    .doesNotThrowAnyException();
        }
    }

    @Nested
    @DisplayName("Nhiều vi phạm cùng lúc")
    class MultipleViolations {

        @Test
        @DisplayName("Cả JWT lẫn HMAC dùng placeholder → báo cả hai, giữ nguyên thứ tự")
        void findUnconfiguredSecrets_multiplePlaceholders_reportsAllInOrder() {
            var config = secrets(
                    "dev-only-secret-please-change-min-32bytes",
                    "dev-only-centrifugo-hmac-please-change-min-32bytes");

            var violations = SecretsGuard.findUnconfiguredSecrets(config);

            assertThat(violations)
                    .as("báo đúng cả hai biến theo thứ tự đầu vào")
                    .containsExactly("APP_JWT_SECRET", "CENTRIFUGO_HMAC_SECRET");
        }
    }
}
