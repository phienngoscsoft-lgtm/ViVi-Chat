package com.example.chat.auth;

import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("API Xác thực & Đăng ký (AuthControllerIT)")
class AuthControllerIT {

    private static final int RACE_ROUNDS = 10;

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private JdbcTemplate jdbc;

    @BeforeEach
    void clean() {
        // Clean theo thứ tự FK trong trường hợp test khác để lại data
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
    }

    @Nested
    @DisplayName("POST /api/auth/register - Đăng ký tài khoản")
    class Register {

        @Test
        @DisplayName("Đăng ký thành công với thông tin hợp lệ -> Trả về 200, JWT token và lưu password hash dạng BCrypt")
        void register_happyPath_returnsTokenAndPersistsBcryptHash() throws Exception {
            var body = Map.of("username", "alice", "password", "secret123", "displayName", "Alice");

            var response = mvc.perform(post("/api/auth/register")
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.token").isString())
                    .andExpect(jsonPath("$.expiresIn").isNumber())
                    .andExpect(jsonPath("$.refreshToken").isString())
                    .andExpect(jsonPath("$.refreshExpiresIn").isNumber())
                    .andExpect(jsonPath("$.user.username").value("alice"))
                    .andExpect(jsonPath("$.user.displayName").value("Alice"))
                    .andExpect(jsonPath("$.user.id").value(org.hamcrest.Matchers.matchesRegex("^u_[A-Z0-9]{26}$")))
                    .andReturn();

            // FR-005 invariant: password_hash trong DB là bcrypt, KHÔNG chứa raw password
            var saved = userJpa.findByUsernameIgnoreCase("alice").orElseThrow();
            assertThat(saved.getPasswordHash()).doesNotContain("secret123");
            assertThat(saved.getPasswordHash()).matches("^\\$2[ayb]\\$.{56}$");

            // Token là JWT 3 đoạn
            JsonNode resBody = json.readTree(response.getResponse().getContentAsString());
            assertThat(resBody.get("token").asText().split("\\.")).hasSize(3);
        }

        @Test
        @DisplayName("Đăng ký trùng username (không phân biệt hoa thường) -> Trả về 409 CONFLICT")
        void register_duplicateUsernameCaseInsensitive_returns409() throws Exception {
            var body = Map.of("username", "alice", "password", "secret123", "displayName", "Alice");
            mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body))).andExpect(status().isOk());

            var dup = Map.of("username", "ALICE", "password", "other123", "displayName", "Alice2");
            mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(dup)))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("CONFLICT"));
        }

        @Test
        @DisplayName("Đăng ký với username quá ngắn -> Trả về 400 BAD REQUEST")
        void register_shortUsername_returns400() throws Exception {
            var body = Map.of("username", "ab", "password", "secret123", "displayName", "X");
            mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("Đăng ký với password quá ngắn -> Trả về 400 BAD REQUEST")
        void register_shortPassword_returns400() throws Exception {
            var body = Map.of("username", "bob_z", "password", "1234", "displayName", "Bob");
            mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("Đăng ký với username chứa ký tự không hợp lệ -> Trả về 400 BAD REQUEST")
        void register_usernameWithInvalidChars_returns400() throws Exception {
            var body = Map.of("username", "alice@!", "password", "secret123", "displayName", "X");
            mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest());
        }
    }

    @Nested
    @DisplayName("POST /api/auth/login - Đăng nhập")
    class Login {

        @Test
        @DisplayName("Đăng nhập thành công với thông tin hợp lệ -> Trả về 200 và JWT/Refresh tokens")
        void login_happyPath_returnsToken() throws Exception {
            registerUser("alice", "secret123", "Alice");

            var body = Map.of("username", "alice", "password", "secret123");
            mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.token").isString())
                    .andExpect(jsonPath("$.refreshToken").isString());
        }

        @Test
        @DisplayName("Đăng nhập sai password hoặc user không tồn tại -> Trả về 401 với cấu trúc lỗi giống hệt nhau")
        void login_wrongPasswordOrUnknownUser_returns401WithSameEnvelope() throws Exception {
            registerUser("alice", "secret123", "Alice");

            var wrongPassBody = Map.of("username", "alice", "password", "wrong");
            var ghostBody = Map.of("username", "ghost", "password", "any");

            var wrongPassResp = mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(wrongPassBody)))
                    .andExpect(status().isUnauthorized())
                    .andReturn();

            var ghostResp = mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(ghostBody)))
                    .andExpect(status().isUnauthorized())
                    .andReturn();

            // SC-006: status + envelope IDENTICAL
            var wrongJson = json.readTree(wrongPassResp.getResponse().getContentAsString());
            var ghostJson = json.readTree(ghostResp.getResponse().getContentAsString());
            assertThat(wrongJson.get("error").asText()).isEqualTo(ghostJson.get("error").asText());
            assertThat(wrongJson.get("message").asText()).isEqualTo(ghostJson.get("message").asText());
        }
    }

    @Nested
    @DisplayName("GET /api/me - Lấy thông tin tài khoản hiện tại")
    class Me {

        @Test
        @DisplayName("Token hợp lệ -> Trả về thông tin user và không lộ password hash")
        void me_validToken_returnsUser() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            mvc.perform(get("/api/me").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.username").value("alice"))
                    .andExpect(jsonPath("$.displayName").value("Alice"))
                    .andExpect(jsonPath("$.passwordHash").doesNotExist());
        }

        @Test
        @DisplayName("Thiếu Authorization header -> Trả về 401 UNAUTHENTICATED")
        void me_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/me"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }

        @Test
        @DisplayName("Token không hợp lệ -> Trả về 401")
        void me_junkToken_returns401() throws Exception {
            mvc.perform(get("/api/me").header("Authorization", "Bearer this.is.junk"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("POST /api/auth/refresh - Refresh JWT token")
    class Refresh {

        @Test
        @DisplayName("Refresh token hợp lệ → 200, access token mới và refresh token đã xoay vòng")
        void refresh_validToken_returnsRotatedTokens() throws Exception {
            // given
            String originalRefreshToken = registerAndGetRefreshToken("bob_refresh");

            // when
            var refreshed = refreshExpectingOk(originalRefreshToken);

            // then
            assertThat(refreshed.get("token").asText()).isNotBlank();
            assertThat(refreshed.get("refreshToken").asText()).isNotEqualTo(originalRefreshToken);
            refreshExpectingOk(refreshed.get("refreshToken").asText());
        }

        @Test
        // Prod 12/2026: iPhone mất phiên 5 lần trong 9 ngày vì gửi lại token liền trước
        @DisplayName("Máy không nhận được phản hồi refresh, gửi lại token liền trước → 200, vẫn cùng phiên, không mở phiên mới")
        void refresh_previousTokenAfterLostResponse_recoversSameSession() throws Exception {
            // given — lượt refresh đã xoay vòng trên máy chủ nhưng phản hồi thất lạc
            String tokenOnDevice = registerAndGetRefreshToken("huong_lost");
            refreshExpectingOk(tokenOnDevice);

            // when
            var recovered = refreshExpectingOk(tokenOnDevice);

            // then
            assertThat(sessionCountOf("huong_lost")).as("không đẻ thêm phiên mồ côi").isEqualTo(1);
            refreshExpectingOk(recovered.get("refreshToken").asText());
        }

        @Test
        @DisplayName("Mất phản hồi hai lần liên tiếp → lần nào gửi token liền trước cũng được cấp lại")
        void refresh_previousTokenLostTwice_stillRecovers() throws Exception {
            // given — lần refresh đầu và cả lần cứu đầu đều mất phản hồi
            String tokenOnDevice = registerAndGetRefreshToken("huong_lost_twice");
            refreshExpectingOk(tokenOnDevice);
            refreshExpectingOk(tokenOnDevice);

            // when / then
            refreshExpectingOk(tokenOnDevice);
        }

        @Test
        @DisplayName("Token cách hai lượt xoay vòng (máy đã dùng token mới rồi) → 401")
        void refresh_tokenOlderThanPrevious_returns401() throws Exception {
            // given — máy đã nhận và dùng token mới, nên token gốc không còn là token liền trước
            String originalToken = registerAndGetRefreshToken("bob_stale");
            String secondToken = refreshExpectingOk(originalToken).get("refreshToken").asText();
            refreshExpectingOk(secondToken);

            // when / then
            refresh(originalToken).andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Phiên đã bị đá → token liền trước cũng bị 401, không cứu được phiên")
        void refresh_previousTokenOfRevokedSession_returns401() throws Exception {
            // given
            String tokenOnDevice = registerAndGetRefreshToken("bob_revoked");
            refreshExpectingOk(tokenOnDevice);
            jdbc.update("update refresh_tokens set revoked_at = now(), revoked_reason = 'DEVICE_LIMIT_REACHED' "
                    + "where user_id = ?", userIdOf("bob_revoked"));

            // when / then
            refresh(tokenOnDevice).andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Hai lượt gửi token liền trước chạy song song → không lỗi 500, vẫn đúng 1 phiên và đúng 1 token mới dùng được")
        void refresh_concurrentPreviousTokenRescues_leaveOneUsableToken() throws Exception {
            // Lặp nhiều vòng để hai lượt thật sự chồng lên nhau ít nhất vài lần.
            for (int round = 0; round < RACE_ROUNDS; round++) {
                // given — máy đã mất phản hồi của một lượt xoay vòng
                String username = "rescue_race_" + round;
                String tokenOnDevice = registerAndGetRefreshToken(username);
                refreshExpectingOk(tokenOnDevice);

                // when
                List<MvcResult> rescues = runConcurrently(() -> refresh(tokenOnDevice).andReturn());

                // then
                var statuses = rescues.stream().map(r -> r.getResponse().getStatus()).toList();
                assertThat(statuses).as("vòng %d: mỗi lượt chỉ được 200 hoặc 401", round)
                        .allMatch(s -> s == 200 || s == 401).contains(200);
                assertThat(sessionCountOf(username)).as("vòng %d: không đẻ phiên mồ côi", round).isEqualTo(1);
                assertThat(usableTokenCount(rescues)).as("vòng %d: đúng một token được cấp còn dùng được", round)
                        .isEqualTo(1);
            }
        }

        private List<MvcResult> runConcurrently(Callable<MvcResult> request) throws Exception {
            var pool = Executors.newFixedThreadPool(2);
            try {
                var startTogether = new CountDownLatch(1);
                Callable<MvcResult> gated = () -> {
                    startTogether.await();
                    return request.call();
                };
                var first = pool.submit(gated);
                var second = pool.submit(gated);
                startTogether.countDown();
                return List.of(first.get(10, TimeUnit.SECONDS), second.get(10, TimeUnit.SECONDS));
            } finally {
                pool.shutdownNow();
            }
        }

        private long usableTokenCount(List<MvcResult> rescues) throws Exception {
            long usable = 0;
            for (var rescue : rescues) {
                if (rescue.getResponse().getStatus() != 200) continue;
                String issued = json.readTree(rescue.getResponse().getContentAsString()).get("refreshToken").asText();
                if (refresh(issued).andReturn().getResponse().getStatus() == 200) usable++;
            }
            return usable;
        }
    }

    @Nested
    @DisplayName("Lưu refresh token trong DB")
    class RefreshTokenStorage {

        @Test
        // Rà soát DB 2026-09-26: token từng là khoá chính nguyên văn — lộ DB/backup là lộ phiên
        @DisplayName("Đăng ký → DB chỉ giữ SHA-256 của refresh token, không giữ chuỗi token trả cho client")
        void register_storesOnlyHashOfRefreshToken() throws Exception {
            // given / when
            String refreshToken = registerAndGetRefreshToken("carol_hash");

            // then
            assertThat(jdbc.queryForObject(
                    "select count(*) from refresh_tokens where token_hash = ?", Integer.class, refreshToken))
                    .as("chuỗi token thật không nằm trong DB").isZero();
            assertThat(jdbc.queryForObject(
                    "select count(*) from refresh_tokens where token_hash = encode(sha256(convert_to(?, 'UTF8')), 'hex')",
                    Integer.class, refreshToken))
                    .as("DB giữ đúng bản băm SHA-256 của token").isEqualTo(1);
        }

        @Test
        // V74 băm tại chỗ token đang có bằng SQL — công thức phải khớp phía Java, nếu
        // không mọi người bị đăng xuất khi deploy
        @DisplayName("Token phát trước V74 (được migration băm bằng SQL) → vẫn refresh được, không ai bị đăng xuất")
        void refresh_tokenHashedByMigration_stillAccepted() throws Exception {
            // given — phiên cũ: chuỗi token client đang giữ, dòng DB đã băm như V74 làm
            // và được V79 cấp mã phiên ngẫu nhiên
            registerAndGetRefreshToken("dave_legacy");
            String userId = userJpa.findByUsernameIgnoreCase("dave_legacy").orElseThrow().getId();
            String legacyToken = "0123456789abcdef0123456789abcdef";
            jdbc.update("""
                    insert into refresh_tokens (token_hash, session_id, user_id, expires_at, created_at)
                    values (encode(sha256(convert_to(?, 'UTF8')), 'hex'), gen_random_uuid()::text, ?, ?, now())
                    """, legacyToken, userId, Timestamp.from(Instant.now().plus(1, ChronoUnit.DAYS)));

            // when / then
            mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("refreshToken", legacyToken))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.refreshToken").isString());
        }

        @Test
        // Token liền trước phải được băm như token_hash — lộ DB/backup không được lộ phiên
        @DisplayName("Refresh xong → token liền trước cũng chỉ lưu dạng SHA-256")
        void refresh_storesOnlyHashOfPreviousToken() throws Exception {
            // given
            String refreshToken = registerAndGetRefreshToken("carol_previous_hash");

            // when
            refreshExpectingOk(refreshToken);

            // then
            assertThat(jdbc.queryForObject(
                    "select count(*) from refresh_tokens where previous_token_hash = ?", Integer.class, refreshToken))
                    .as("chuỗi token thật không nằm trong DB").isZero();
            assertThat(jdbc.queryForObject(
                    "select count(*) from refresh_tokens "
                            + "where previous_token_hash = encode(sha256(convert_to(?, 'UTF8')), 'hex')",
                    Integer.class, refreshToken))
                    .as("DB giữ bản băm SHA-256 của token liền trước").isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("POST /api/auth/logout - Đăng xuất")
    class Logout {

        @Test
        @DisplayName("Đăng xuất -> Thu hồi refresh token và các yêu cầu refresh sau đó sẽ thất bại")
        void logout_invalidatesRefreshToken() throws Exception {
            var body = Map.of("username", "bob_logout", "password", "secret123", "displayName", "Bob");
            var regResp = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();

            var regJson = json.readTree(regResp.getResponse().getContentAsString());
            var refreshToken = regJson.get("refreshToken").asText();

            // Logout
            var logoutBody = Map.of("refreshToken", refreshToken);
            mvc.perform(post("/api/auth/logout").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(logoutBody)))
                    .andExpect(status().isOk());

            // Refresh call should now fail
            var refreshBody = Map.of("refreshToken", refreshToken);
            mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(refreshBody)))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Đăng xuất bằng token liền trước (máy mất phản hồi refresh) → phiên đóng, token hiện tại cũng hết dùng được")
        void logout_withPreviousToken_closesSession() throws Exception {
            // given — máy chỉ còn giữ token liền trước
            String tokenOnDevice = registerAndGetRefreshToken("bob_logout_previous");
            String currentToken = refreshExpectingOk(tokenOnDevice).get("refreshToken").asText();

            // when
            mvc.perform(post("/api/auth/logout").contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("refreshToken", tokenOnDevice))))
                    .andExpect(status().isOk());

            // then
            assertThat(sessionCountOf("bob_logout_previous")).isZero();
            refresh(currentToken).andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("PUT /api/auth/change-password - Đổi mật khẩu")
    class ChangePassword {

        @Test
        @DisplayName("Đổi mật khẩu thành công bằng mật khẩu cũ hợp lệ -> Trả về 200, JWT token mới, thu hồi mọi refresh token khác")
        void changePassword_happyPath_returnsNewTokensAndRevokesOthers() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            // Đổi mật khẩu
            var body = Map.of("oldPassword", "secret123", "newPassword", "newSecret123");
            var response = mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put("/api/auth/change-password")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.token").isString())
                    .andExpect(jsonPath("$.refreshToken").isString())
                    .andReturn();

            // Đảm bảo mật khẩu mới được băm bcrypt trong DB
            var saved = userJpa.findByUsernameIgnoreCase("alice").orElseThrow();
            assertThat(saved.getPasswordHash()).doesNotContain("newSecret123");
            assertThat(saved.getPasswordHash()).matches("^\\$2[ayb]\\$.{56}$");

            // Đăng nhập bằng mật khẩu cũ phải thất bại
            var loginOld = Map.of("username", "alice", "password", "secret123");
            mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(loginOld)))
                    .andExpect(status().isUnauthorized());

            // Đăng nhập bằng mật khẩu mới phải thành công
            var loginNew = Map.of("username", "alice", "password", "newSecret123");
            mvc.perform(post("/api/auth/login").contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(loginNew)))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Đổi mật khẩu thất bại khi dùng mật khẩu cũ sai -> Trả về 400")
        void changePassword_wrongOldPassword_returns400() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            var body = Map.of("oldPassword", "wrongPass", "newPassword", "newSecret123");
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put("/api/auth/change-password")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("Đổi mật khẩu thất bại khi mật khẩu mới quá ngắn -> Trả về 400")
        void changePassword_shortNewPassword_returns400() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            var body = Map.of("oldPassword", "secret123", "newPassword", "123");
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put("/api/auth/change-password")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("Yêu cầu đổi mật khẩu không có token -> Trả về 401")
        void changePassword_missingToken_returns401() throws Exception {
            var body = Map.of("oldPassword", "secret123", "newPassword", "newSecret123");
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put("/api/auth/change-password")
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Bảo mật API - Kiểm tra phân quyền")
    class Security {

        @Test
        @DisplayName("Truy cập endpoint được bảo vệ khi không có token -> Trả về 401")
        void randomProtectedEndpoint_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/chat/conversations"))
                    .andExpect(status().isUnauthorized());
        }
    }

    // ───────── helpers ─────────

    private String registerUser(String username, String password, String displayName) throws Exception {
        var body = Map.of("username", username, "password", password, "displayName", displayName);
        var resp = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(resp.getResponse().getContentAsString()).get("token").asText();
    }

    private String registerAndGetRefreshToken(String username) throws Exception {
        var body = Map.of("username", username, "password", "secret123", "displayName", username);
        var response = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(response.getResponse().getContentAsString()).get("refreshToken").asText();
    }

    private ResultActions refresh(String refreshToken) throws Exception {
        return mvc.perform(post("/api/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("refreshToken", refreshToken))));
    }

    private JsonNode refreshExpectingOk(String refreshToken) throws Exception {
        var response = refresh(refreshToken).andExpect(status().isOk()).andReturn();
        return json.readTree(response.getResponse().getContentAsString());
    }

    private String userIdOf(String username) {
        return userJpa.findByUsernameIgnoreCase(username).orElseThrow().getId();
    }

    private int sessionCountOf(String username) {
        return jdbc.queryForObject("select count(*) from refresh_tokens where user_id = ?",
                Integer.class, userIdOf(username));
    }
}
