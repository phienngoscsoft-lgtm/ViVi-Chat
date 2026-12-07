package com.example.chat.notification.settings;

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

import java.util.HashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("API Cài đặt thông báo cấp tài khoản (/api/me/notification-settings)")
class UserNotificationSettingsControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private UserNotificationSettingsRepository settingsRepo;

    @BeforeEach
    void clean() {
        settingsRepo.deleteAll();
        userJpa.deleteAll();
    }

    @Nested
    @DisplayName("GET /api/me/notification-settings")
    class Get {

        @Test
        @DisplayName("Chưa từng đổi cài đặt → trả mặc định bật cả ba công tắc")
        void neverChanged_returnsAllEnabledByDefault() throws Exception {
            String token = registerUser("alice");

            mvc.perform(get("/api/me/notification-settings")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.showNotifications").value(true))
                    .andExpect(jsonPath("$.previewMessage").value(true))
                    .andExpect(jsonPath("$.playSound").value(true));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void missingAuth_returns401() throws Exception {
            mvc.perform(get("/api/me/notification-settings"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("PUT /api/me/notification-settings")
    class Update {

        @Test
        @DisplayName("Tắt cả ba công tắc → lưu vào DB và GET sau đó đọc lại đúng giá trị")
        void turnAllOff_isPersistedAndReadBack() throws Exception {
            // given
            String token = registerUser("alice");

            // when
            mvc.perform(put("/api/me/notification-settings")
                            .header("Authorization", "Bearer " + token)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(settingsBody(false, false, false))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.showNotifications").value(false));

            // then — đọc lại qua API và qua DB đều thấy giá trị mới
            mvc.perform(get("/api/me/notification-settings")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.showNotifications").value(false))
                    .andExpect(jsonPath("$.previewMessage").value(false))
                    .andExpect(jsonPath("$.playSound").value(false));
            assertThat(settingsRepo.findAll())
                    .as("phải sinh đúng một dòng cài đặt cho người dùng vừa đổi")
                    .hasSize(1);
        }

        @Test
        @DisplayName("Gọi PUT hai lần cùng giá trị → idempotent, vẫn chỉ một dòng trong DB")
        void repeatedUpdate_isIdempotent() throws Exception {
            String token = registerUser("alice");
            var body = json.writeValueAsString(settingsBody(true, false, true));

            for (int i = 0; i < 2; i++) {
                mvc.perform(put("/api/me/notification-settings")
                                .header("Authorization", "Bearer " + token)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(body))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.previewMessage").value(false));
            }

            assertThat(settingsRepo.findAll()).hasSize(1);
        }

        @Test
        @DisplayName("Thiếu một công tắc trong body → 400 VALIDATION_FAILED")
        void missingField_returns400() throws Exception {
            String token = registerUser("alice");
            var incomplete = Map.of("showNotifications", true, "previewMessage", true);

            mvc.perform(put("/api/me/notification-settings")
                            .header("Authorization", "Bearer " + token)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(incomplete)))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("Cài đặt của người này không ảnh hưởng người khác")
        void settingsAreScopedPerUser() throws Exception {
            String aliceToken = registerUser("alice");
            String bobToken = registerUser("bob");

            mvc.perform(put("/api/me/notification-settings")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(settingsBody(false, false, false))))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/me/notification-settings")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.showNotifications").value(true));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void missingAuth_returns401() throws Exception {
            mvc.perform(put("/api/me/notification-settings")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(settingsBody(true, true, true))))
                    .andExpect(status().isUnauthorized());
        }
    }

    private static Map<String, Object> settingsBody(boolean show, boolean preview, boolean sound) {
        // HashMap chứ không Map.of: giữ chỗ cho giá trị null khi cần dựng body thiếu field.
        var body = new HashMap<String, Object>();
        body.put("showNotifications", show);
        body.put("previewMessage", preview);
        body.put("playSound", sound);
        return body;
    }

    private String registerUser(String username) throws Exception {
        var body = Map.of("username", username, "password", "secret123", "displayName", username);
        var resp = mvc.perform(post("/api/auth/register").contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(resp.getResponse().getContentAsString()).get("token").asText();
    }
}
