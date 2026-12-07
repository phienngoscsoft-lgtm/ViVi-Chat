package com.example.chat.chat.message;

import com.example.chat.auth.AppJwtService;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = "app.message.retention.days=90")
@DisplayName("GET /api/retention-policy (RetentionPolicyControllerIT)")
class RetentionPolicyControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private AppJwtService jwt;

    @Test
    @DisplayName("Đã đăng nhập → trả số ngày giữ tin theo cấu hình máy chủ")
    void policy_authenticated_returnsConfiguredDays() throws Exception {
        String token = jwt.issue("u_any", "any");

        mvc.perform(get("/api/retention-policy").header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.messageRetentionDays").value(90));
    }

    @Test
    @DisplayName("Thiếu token → 401")
    void policy_missingToken_returns401() throws Exception {
        mvc.perform(get("/api/retention-policy")).andExpect(status().isUnauthorized());
    }
}
