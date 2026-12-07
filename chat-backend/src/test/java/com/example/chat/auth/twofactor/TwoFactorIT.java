package com.example.chat.auth.twofactor;

import com.example.chat.audit.AuditAction;
import com.example.chat.auth.PasswordHasher;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.User;
import com.example.chat.user.UserJpaRepository;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UserRole;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import java.time.Instant;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Xác thực 2 lớp (TwoFactorIT)")
class TwoFactorIT {

    private static final String PASSWORD = "matkhau123";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserRepository userRepository;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PasswordHasher hasher;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;

    @BeforeEach
    void clean() {
        jdbc.update("DELETE FROM audit_events");
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll(); // user_two_factor, user_recovery_codes xoá theo ON DELETE CASCADE
    }

    // ---------- helpers ----------

    private User createUser(String username) {
        return userRepository.save(username, hasher.hash(PASSWORD), username);
    }

    private ResultActions login(String username) throws Exception {
        return mvc.perform(post("/api/auth/login").contentType(APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("username", username, "password", PASSWORD))));
    }

    private JsonNode body(ResultActions result) throws Exception {
        return json.readTree(result.andReturn().getResponse().getContentAsString());
    }

    private String accessToken(String username) throws Exception {
        return body(login(username).andExpect(status().isOk())).get("token").asText();
    }

    private ResultActions completeLogin(String challengeToken, String code) throws Exception {
        return mvc.perform(post("/api/auth/login/two-factor").contentType(APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("challengeToken", challengeToken, "code", code))));
    }

    /** Mã của bước kế tiếp — bước hiện tại đã bị dùng lúc bật 2FA nên dùng lại sẽ bị chặn. */
    private static String nextCode(byte[] secret) {
        return TotpCodes.codeAt(secret, TotpCodes.stepAt(Instant.now()) + 1);
    }

    private static String currentCode(byte[] secret) {
        return TotpCodes.codeAt(secret, TotpCodes.stepAt(Instant.now()));
    }

    /** Thiết lập + bật 2FA qua API thật. */
    private Enrollment enroll(String username) throws Exception {
        String token = accessToken(username);
        JsonNode setup = body(mvc.perform(post("/api/me/two-factor/setup")
                .header("Authorization", "Bearer " + token)).andExpect(status().isOk()));
        byte[] secret = Base32.decode(setup.get("secret").asText());
        JsonNode enabled = body(mvc.perform(post("/api/me/two-factor/enable")
                        .header("Authorization", "Bearer " + token)
                        .contentType(APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("code", currentCode(secret)))))
                .andExpect(status().isOk()));
        return new Enrollment(token, secret, enabled.get("recoveryCodes").get(0).asText(),
                enabled.get("recoveryCodes").size());
    }

    private record Enrollment(String accessToken, byte[] secret, String firstRecoveryCode, int recoveryCodeCount) {}

    private long auditCount(AuditAction action) {
        Long count = jdbc.queryForObject("SELECT count(*) FROM audit_events WHERE action = ?", Long.class, action.name());
        return count == null ? 0 : count;
    }

    // ---------- tests ----------

    @Nested
    @DisplayName("Thiết lập")
    class Setup {

        @Test
        @DisplayName("Thiết lập → trả secret + URI otpauth; nhập đúng mã → bật, nhận 10 mã dự phòng")
        void setupAndEnable_returnsRecoveryCodes() throws Exception {
            createUser("alice");
            String token = accessToken("alice");

            JsonNode setup = body(mvc.perform(post("/api/me/two-factor/setup")
                    .header("Authorization", "Bearer " + token)).andExpect(status().isOk()));
            assertThat(setup.get("otpauthUri").asText())
                    .startsWith("otpauth://totp/ViVi%20Chat:alice?secret=" + setup.get("secret").asText());

            byte[] secret = Base32.decode(setup.get("secret").asText());
            mvc.perform(post("/api/me/two-factor/enable")
                            .header("Authorization", "Bearer " + token)
                            .contentType(APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("code", currentCode(secret)))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.recoveryCodes.length()").value(TwoFactorService.RECOVERY_CODE_COUNT));

            mvc.perform(get("/api/me/two-factor").header("Authorization", "Bearer " + token))
                    .andExpect(jsonPath("$.enabled").value(true))
                    .andExpect(jsonPath("$.recoveryCodesRemaining").value(TwoFactorService.RECOVERY_CODE_COUNT));
            assertThat(auditCount(AuditAction.TWO_FACTOR_ENABLED)).isEqualTo(1);
        }

        @Test
        @DisplayName("Secret trong DB được mã hoá, không phải chuỗi Base32 gốc")
        void secret_isEncryptedAtRest() throws Exception {
            User alice = createUser("alice");
            Enrollment enrollment = enroll("alice");

            String stored = jdbc.queryForObject(
                    "SELECT secret_encrypted FROM user_two_factor WHERE user_id = ?", String.class, alice.id());
            assertThat(stored).isNotBlank().doesNotContain(Base32.encode(enrollment.secret()));
        }

        @Test
        @DisplayName("Nhập sai mã khi bật → 400 INVALID_TWO_FACTOR_CODE, 2FA vẫn tắt")
        void enable_wrongCode_rejected() throws Exception {
            createUser("alice");
            String token = accessToken("alice");
            mvc.perform(post("/api/me/two-factor/setup").header("Authorization", "Bearer " + token));

            mvc.perform(post("/api/me/two-factor/enable")
                            .header("Authorization", "Bearer " + token)
                            .contentType(APPLICATION_JSON)
                            .content("{\"code\":\"000000\"}"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value(TwoFactorService.INVALID_CODE));
            mvc.perform(get("/api/me/two-factor").header("Authorization", "Bearer " + token))
                    .andExpect(jsonPath("$.enabled").value(false));
        }
    }

    @Nested
    @DisplayName("Đăng nhập 2 bước")
    class Login {

        @Test
        @DisplayName("Đúng mật khẩu → chưa có token, chỉ có challengeToken; nhập đúng mã → có token")
        void login_requiresSecondStep() throws Exception {
            createUser("alice");
            Enrollment enrollment = enroll("alice");

            JsonNode challenge = body(login("alice").andExpect(status().isOk()));
            assertThat(challenge.get("twoFactorRequired").asBoolean()).isTrue();
            assertThat(challenge.has("token")).as("chưa được phát access token").isFalse();

            completeLogin(challenge.get("challengeToken").asText(), nextCode(enrollment.secret()))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.token").isNotEmpty())
                    .andExpect(jsonPath("$.user.username").value("alice"));
        }

        @Test
        @DisplayName("Sai mã → 401 INVALID_TWO_FACTOR_CODE và ghi LOGIN_FAILED")
        void login_wrongCode_rejectedAndAudited() throws Exception {
            createUser("alice");
            enroll("alice");
            String challenge = body(login("alice")).get("challengeToken").asText();

            completeLogin(challenge, "000000")
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value(TwoFactorService.INVALID_CODE));
            assertThat(auditCount(AuditAction.LOGIN_FAILED)).isEqualTo(1);
        }

        @Test
        @DisplayName("Cùng một mã dùng hai lần → lần hai bị chặn (chống nhìn trộm dùng lại)")
        void login_replayedCode_rejected() throws Exception {
            createUser("alice");
            Enrollment enrollment = enroll("alice");
            String code = nextCode(enrollment.secret());

            completeLogin(body(login("alice")).get("challengeToken").asText(), code).andExpect(status().isOk());
            completeLogin(body(login("alice")).get("challengeToken").asText(), code)
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Mã dự phòng đăng nhập được đúng một lần")
        void login_recoveryCode_singleUse() throws Exception {
            createUser("alice");
            Enrollment enrollment = enroll("alice");
            String recoveryCode = enrollment.firstRecoveryCode().toLowerCase(); // gõ chữ thường vẫn nhận

            completeLogin(body(login("alice")).get("challengeToken").asText(), recoveryCode)
                    .andExpect(status().isOk());
            completeLogin(body(login("alice")).get("challengeToken").asText(), recoveryCode)
                    .andExpect(status().isUnauthorized());
            assertThat(auditCount(AuditAction.TWO_FACTOR_RECOVERY_CODE_USED)).isEqualTo(1);
        }

        @Test
        @DisplayName("challengeToken KHÔNG dùng được như access token")
        void challengeToken_notAcceptedAsAccessToken() throws Exception {
            createUser("alice");
            enroll("alice");
            String challenge = body(login("alice")).get("challengeToken").asText();

            mvc.perform(get("/api/me").header("Authorization", "Bearer " + challenge))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("challengeToken rác / hết hạn → 401 TWO_FACTOR_CHALLENGE_EXPIRED")
        void login_invalidChallenge_rejected() throws Exception {
            completeLogin("rac.rac.rac", "123456")
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("TWO_FACTOR_CHALLENGE_EXPIRED"));
        }
    }

    @Nested
    @DisplayName("Tắt / gỡ 2FA")
    class Disable {

        @Test
        @DisplayName("Tự tắt bằng mã đúng → lần sau đăng nhập chỉ cần mật khẩu")
        void disable_withValidCode_backToPasswordOnly() throws Exception {
            createUser("alice");
            Enrollment enrollment = enroll("alice");

            mvc.perform(post("/api/me/two-factor/disable")
                            .header("Authorization", "Bearer " + enrollment.accessToken())
                            .contentType(APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("code", nextCode(enrollment.secret())))))
                    .andExpect(status().isNoContent());

            login("alice").andExpect(jsonPath("$.token").isNotEmpty());
        }

        @Test
        @DisplayName("Tự tắt bằng mã sai → 400, 2FA vẫn bật")
        void disable_wrongCode_rejected() throws Exception {
            createUser("alice");
            Enrollment enrollment = enroll("alice");

            mvc.perform(post("/api/me/two-factor/disable")
                            .header("Authorization", "Bearer " + enrollment.accessToken())
                            .contentType(APPLICATION_JSON)
                            .content("{\"code\":\"000000\"}"))
                    .andExpect(status().isBadRequest());
            login("alice").andExpect(jsonPath("$.twoFactorRequired").value(true));
        }

        @Test
        @DisplayName("Admin gỡ 2FA cho người mất điện thoại → họ đăng nhập bằng mật khẩu, có nhật ký")
        void adminReset_removesTwoFactor() throws Exception {
            userRepository.updateRole(createUser("quantri").id(), UserRole.ADMIN);
            User alice = createUser("alice");
            enroll("alice");
            String adminToken = accessToken("quantri");

            mvc.perform(delete("/api/users/" + alice.id() + "/two-factor")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isNoContent());

            login("alice").andExpect(jsonPath("$.token").isNotEmpty());
            assertThat(auditCount(AuditAction.TWO_FACTOR_RESET)).isEqualTo(1);
        }

        @Test
        @DisplayName("Người thường gọi API gỡ 2FA của người khác → 403")
        void adminReset_byNonAdmin_forbidden() throws Exception {
            createUser("bob");
            User alice = createUser("alice");
            String bobToken = accessToken("bob");

            mvc.perform(delete("/api/users/" + alice.id() + "/two-factor")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden());
        }
    }
}
