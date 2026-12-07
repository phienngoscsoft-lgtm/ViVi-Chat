package com.example.chat.license;

import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.Optional;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("GET /api/license/status — trạng thái bản quyền cho client")
class LicenseControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;

    @MockBean private LicenseCheckerService licenseChecker;

    private String token;

    @BeforeEach
    void setUp() throws Exception {
        // Dọn con→cha: một hội thoại còn sót (từ suite khác, hoặc từ một lần chạy
        // bị ngắt — DB test `chat_test` dùng chung và sống qua nhiều lần chạy) khoá
        // cứng `users` bằng FK conversations.created_by, làm cả lớp này ngã ở dòng
        // đầu tiên vì một lý do chẳng liên quan gì tới bản quyền.
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
        when(licenseChecker.currentUserLimit()).thenReturn(Optional.empty());
        when(licenseChecker.currentSnapshot()).thenReturn(Optional.empty());
        token = registerUser("alice");
    }

    @Nested
    @DisplayName("Xác thực")
    class Authentication {

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void status_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/license/status"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Nội dung trạng thái")
    class StatusPayload {

        @Test
        @DisplayName("Chạy từ mã nguồn (không thực thi bản quyền) → enforced=false, client không hiển thị gì")
        void status_notEnforced_returnsEnforcedFalse() throws Exception {
            mvc.perform(get("/api/license/status").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.enforced").value(false))
                    .andExpect(jsonPath("$.status").value("NOT_ENFORCED"));
        }

        @Test
        @DisplayName("License sắp hết hạn → trả số ngày còn lại và hạn mức người dùng")
        void status_expiringSoon_returnsRemainingDays() throws Exception {
            Instant expiresAt = Instant.now().plus(Duration.ofDays(3));
            when(licenseChecker.currentSnapshot()).thenReturn(Optional.of(new LicenseSnapshot(
                    LicenseStatus.EXPIRING_SOON, "CongTyABC", expiresAt,
                    expiresAt.plus(Duration.ofDays(7)), 200)));

            mvc.perform(get("/api/license/status").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.enforced").value(true))
                    .andExpect(jsonPath("$.status").value("EXPIRING_SOON"))
                    .andExpect(jsonPath("$.customerName").value("CongTyABC"))
                    .andExpect(jsonPath("$.daysUntilExpiry").value(2))
                    .andExpect(jsonPath("$.maxUsers").value(200))
                    .andExpect(jsonPath("$.currentUsers").value(1));
        }

        @Test
        @DisplayName("Đang trong ân hạn → daysUntilExpiry = 0, còn daysUntilShutdown đếm ngược tới lúc dừng")
        void status_inGracePeriod_returnsShutdownCountdown() throws Exception {
            Instant expiresAt = Instant.now().minus(Duration.ofDays(2));
            when(licenseChecker.currentSnapshot()).thenReturn(Optional.of(new LicenseSnapshot(
                    LicenseStatus.GRACE, "CongTyABC", expiresAt,
                    expiresAt.plus(Duration.ofDays(7)), 200)));

            mvc.perform(get("/api/license/status").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.status").value("GRACE"))
                    .andExpect(jsonPath("$.daysUntilExpiry").value(0))
                    .andExpect(jsonPath("$.daysUntilShutdown").value(4));
        }
    }

    private String registerUser(String username) throws Exception {
        var body = Map.of("username", username, "password", "secret123", "displayName", username);
        String response = mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(response).get("token").asText();
    }
}
