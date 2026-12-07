package com.example.chat.notification;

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
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import java.util.Map;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("API Quản lý Device Token (DeviceTokenControllerIT)")
class DeviceTokenControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private DeviceTokenJpaRepository deviceTokenJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;

    @BeforeEach
    void clean() {
        deviceTokenJpa.deleteAll();
        // Dọn con→cha: hội thoại do suite khác để lại trong DB test dùng chung khoá cứng
        // `users` bằng FK conversations.created_by, làm cả lớp này ngã vì một lý do
        // không liên quan gì tới device token.
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
    }

    @Nested
    @DisplayName("Đăng ký & Hủy Đăng ký Token thiết bị")
    class Registration {

        @Test
        @DisplayName("Đăng ký token thành công -> Trả về 200 và lưu vào database")
        void registerToken_success_savesToDb() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            var body = Map.of(
                    "token", "fcm-token-123",
                    "platform", "android"
            );

            mvc.perform(post("/api/devices/register")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk());

            var saved = deviceTokenJpa.findById("fcm-token-123");
            assertThat(saved).isPresent();
            assertThat(saved.get().getPlatform()).isEqualTo("android");
            assertThat(saved.get().getUserId()).isNotBlank();
        }

        @Test
        // Rà soát DB 2026-09-26: V77 thêm CHECK platform — giá trị lạ phải dừng ở validation
        @DisplayName("Đăng ký với platform ngoài android/ios → 400 VALIDATION_FAILED, không lưu gì")
        void registerToken_unknownPlatform_returns400() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");
            var body = Map.of(
                    "token", "fcm-token-lạ",
                    "platform", "windows"
            );

            mvc.perform(post("/api/devices/register")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
            assertThat(deviceTokenJpa.findById("fcm-token-lạ")).isEmpty();
        }

        @Test
        @DisplayName("Đăng ký token không có Authentication header -> Trả về 401 UNAUTHORIZED")
        void registerToken_missingAuth_returns401() throws Exception {
            var body = Map.of(
                    "token", "fcm-token-123",
                    "platform", "android"
            );

            mvc.perform(post("/api/devices/register")
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Hủy đăng ký token thành công -> Xóa khỏi database")
        void unregisterToken_success_removesFromDb() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            // Register first
            var body = Map.of(
                    "token", "fcm-token-123",
                    "platform", "android"
            );
            mvc.perform(post("/api/devices/register")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk());

            assertThat(deviceTokenJpa.findById("fcm-token-123")).isPresent();

            // Unregister
            var unregisterBody = Map.of(
                    "token", "fcm-token-123"
            );
            mvc.perform(post("/api/devices/unregister")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(unregisterBody)))
                    .andExpect(status().isOk());

            assertThat(deviceTokenJpa.findById("fcm-token-123")).isEmpty();
        }
    }

    @Nested
    @DisplayName("Token VoIP của iPhone")
    class VoipToken {

        private static final String VOIP_TOKEN = "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2";

        @Test
        @DisplayName("iPhone đăng ký kèm voipToken → 200, lưu trên đúng dòng thiết bị, báo máy chủ chưa bật VoIP")
        void register_iosWithVoipToken_savesTokenAndReportsVoipDisabled() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            registerDevice(token, Map.of("token", "fcm-iphone", "platform", "ios", "voipToken", VOIP_TOKEN))
                    .andExpect(status().isOk())
                    // Môi trường test không cấu hình APNs → app phải tự đổ chuông như cũ.
                    .andExpect(jsonPath("$.voipPushEnabled").value(false));

            assertThat(deviceTokenJpa.findById("fcm-iphone").orElseThrow().getVoipToken())
                    .isEqualTo(VOIP_TOKEN);
            assertThat(deviceTokenJpa.findVoipTokensByUserId(userIdOf("alice")))
                    .containsExactly(VOIP_TOKEN);
        }

        @Test
        @DisplayName("Cài lại app (token FCM mới, token VoIP cũ) → chỉ dòng mới giữ token VoIP")
        void register_sameVoipTokenOnNewDevice_movesTokenToNewDevice() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");
            registerDevice(token, Map.of("token", "fcm-cũ", "platform", "ios", "voipToken", VOIP_TOKEN))
                    .andExpect(status().isOk());

            registerDevice(token, Map.of("token", "fcm-mới", "platform", "ios", "voipToken", VOIP_TOKEN))
                    .andExpect(status().isOk());

            assertThat(deviceTokenJpa.findById("fcm-cũ").orElseThrow().getVoipToken())
                    .as("dòng cũ còn token VoIP thì iPhone nhận hai push cho một cuộc gọi")
                    .isNull();
            assertThat(deviceTokenJpa.findById("fcm-mới").orElseThrow().getVoipToken()).isEqualTo(VOIP_TOKEN);
        }

        @Test
        @DisplayName("Đăng ký lại không kèm voipToken → token VoIP đã lưu vẫn còn")
        void register_withoutVoipToken_keepsStoredVoipToken() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");
            registerDevice(token, Map.of("token", "fcm-iphone", "platform", "ios", "voipToken", VOIP_TOKEN))
                    .andExpect(status().isOk());

            registerDevice(token, Map.of("token", "fcm-iphone", "platform", "ios"))
                    .andExpect(status().isOk());

            assertThat(deviceTokenJpa.findById("fcm-iphone").orElseThrow().getVoipToken())
                    .isEqualTo(VOIP_TOKEN);
        }

        @Test
        @DisplayName("voipToken không phải chuỗi hex → 400 VALIDATION_FAILED, không lưu gì")
        void register_malformedVoipToken_returns400() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");

            registerDevice(token, Map.of("token", "fcm-iphone", "platform", "ios",
                    "voipToken", "../../3/device/khac"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));

            assertThat(deviceTokenJpa.findById("fcm-iphone")).isEmpty();
        }

        @Test
        @DisplayName("Hủy đăng ký thiết bị → token VoIP đi theo, người dùng không còn iPhone nào để đổ chuông")
        void unregister_removesVoipTokenWithDevice() throws Exception {
            String token = registerUser("alice", "secret123", "Alice");
            registerDevice(token, Map.of("token", "fcm-iphone", "platform", "ios", "voipToken", VOIP_TOKEN))
                    .andExpect(status().isOk());

            mvc.perform(post("/api/devices/unregister")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("token", "fcm-iphone"))))
                    .andExpect(status().isOk());

            assertThat(deviceTokenJpa.findVoipTokensByUserId(userIdOf("alice"))).isEmpty();
        }

        private org.springframework.test.web.servlet.ResultActions registerDevice(
                String accessToken, Map<String, String> body) throws Exception {
            return mvc.perform(post("/api/devices/register")
                    .header("Authorization", "Bearer " + accessToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)));
        }

        private String userIdOf(String username) {
            return userJpa.findAll().stream()
                    .filter(user -> user.getUsername().equalsIgnoreCase(username))
                    .findFirst().orElseThrow().getId();
        }
    }

    private String registerUser(String username, String password, String displayName) throws Exception {
        var body = Map.of("username", username, "password", password, "displayName", displayName);
        var resp = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(resp.getResponse().getContentAsString()).get("token").asText();
    }
}
