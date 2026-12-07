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

import java.util.Map;
import java.util.Optional;

import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Khi bản quyền hết hiệu lực, backend KHÔNG tắt mà khoá toàn bộ API. Nhờ vậy
 * ứng dụng nhận được lý do rõ ràng thay vì một lỗi mất kết nối.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Khoá hệ thống khi bản quyền hết hiệu lực")
class LicenseEnforcementFilterIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;

    @MockBean private LicenseCheckerService licenseChecker;

    @BeforeEach
    void setUp() {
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
    }

    @Nested
    @DisplayName("Đang bị khoá")
    class Locked {

        @BeforeEach
        void lockSystem() {
            when(licenseChecker.lockReason())
                    .thenReturn(Optional.of("License của [CongTyABC] đã HẾT HẠN và hết cả ân hạn."));
        }

        @Test
        @DisplayName("Gọi API nghiệp vụ → 403 LICENSE_EXPIRED kèm hướng dẫn liên hệ quản trị viên")
        void businessApi_whenLocked_returns403() throws Exception {
            mvc.perform(get("/api/conversations"))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value(LicenseEnforcementFilter.LICENSE_LOCKED_CODE))
                    .andExpect(jsonPath("$.message").value(
                            org.hamcrest.Matchers.containsString("liên hệ quản trị viên")));
        }

        @Test
        @DisplayName("Đăng nhập cũng bị chặn → người dùng thấy lý do ngay từ màn hình đăng nhập")
        void login_whenLocked_returns403() throws Exception {
            var credentials = Map.of("username", "alice", "password", "secret123");

            mvc.perform(post("/api/auth/login")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(credentials)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value(LicenseEnforcementFilter.LICENSE_LOCKED_CODE));
        }

        @Test
        @DisplayName("Thông báo cho người dùng KHÔNG lộ tên khách hàng hay mốc thời gian license")
        void message_whenLocked_hidesInternalDetails() throws Exception {
            mvc.perform(get("/api/conversations"))
                    .andExpect(jsonPath("$.message").value(
                            org.hamcrest.Matchers.not(org.hamcrest.Matchers.containsString("CongTyABC"))));
        }
    }

    @Nested
    @DisplayName("Bản quyền còn hiệu lực")
    class Unlocked {

        @Test
        @DisplayName("Không khoá → request đi tiếp như bình thường (401 vì thiếu token, không phải 403)")
        void businessApi_whenUnlocked_passesThrough() throws Exception {
            when(licenseChecker.lockReason()).thenReturn(Optional.empty());

            mvc.perform(get("/api/conversations"))
                    .andExpect(status().isUnauthorized());
        }
    }
}
