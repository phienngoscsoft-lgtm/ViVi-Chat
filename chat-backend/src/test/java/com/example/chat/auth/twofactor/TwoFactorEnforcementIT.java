package com.example.chat.auth.twofactor;

import com.example.chat.auth.PasswordHasher;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserJpaRepository;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UserRole;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.Map;

import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/** Chính sách {@code app.two-factor.enforcement=ADMINS}: admin chưa bật 2FA chỉ được thiết lập. */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = "app.two-factor.enforcement=ADMINS")
@DisplayName("Bắt buộc 2FA với quản trị viên (TwoFactorEnforcementIT)")
class TwoFactorEnforcementIT {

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
        userJpa.deleteAll();
    }

    private JsonNode loginBody(String username) throws Exception {
        return json.readTree(mvc.perform(post("/api/auth/login").contentType(APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("username", username, "password", PASSWORD))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString());
    }

    @Test
    @DisplayName("Admin chưa bật 2FA → API khác bị 403 TWO_FACTOR_SETUP_REQUIRED, API thiết lập vẫn dùng được")
    void adminWithoutTwoFactor_blockedExceptSetup() throws Exception {
        userRepository.updateRole(userRepository.save("quantri", hasher.hash(PASSWORD), "QT").id(), UserRole.ADMIN);
        String token = loginBody("quantri").get("token").asText();

        mvc.perform(get("/api/users/search").param("q", "a").header("Authorization", "Bearer " + token))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value(TwoFactorEnrollmentFilter.ERROR_CODE));
        mvc.perform(get("/api/me/two-factor").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.setupRequired").value(true));
    }

    @Test
    @DisplayName("Admin bật 2FA rồi làm mới token → dùng app bình thường")
    void adminAfterEnrollmentAndRefresh_unblocked() throws Exception {
        userRepository.updateRole(userRepository.save("quantri", hasher.hash(PASSWORD), "QT").id(), UserRole.ADMIN);
        JsonNode login = loginBody("quantri");
        String token = login.get("token").asText();
        JsonNode setup = json.readTree(mvc.perform(post("/api/me/two-factor/setup")
                .header("Authorization", "Bearer " + token)).andReturn().getResponse().getContentAsString());
        byte[] secret = Base32.decode(setup.get("secret").asText());
        mvc.perform(post("/api/me/two-factor/enable")
                        .header("Authorization", "Bearer " + token)
                        .contentType(APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "code", TotpCodes.codeAt(secret, TotpCodes.stepAt(Instant.now()))))))
                .andExpect(status().isOk());

        String refreshed = json.readTree(mvc.perform(post("/api/auth/refresh").contentType(APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("refreshToken", login.get("refreshToken").asText()))))
                .andExpect(status().isOk()).andReturn().getResponse().getContentAsString()).get("token").asText();

        mvc.perform(get("/api/users/search").param("q", "a").header("Authorization", "Bearer " + refreshed))
                .andExpect(status().isOk());
    }

    @Test
    @DisplayName("Người dùng thường không bị buộc khi chính sách chỉ áp cho admin")
    void regularUser_notBlocked() throws Exception {
        userRepository.save("alice", hasher.hash(PASSWORD), "Alice");
        String token = loginBody("alice").get("token").asText();

        mvc.perform(get("/api/users/search").param("q", "a").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
    }
}
