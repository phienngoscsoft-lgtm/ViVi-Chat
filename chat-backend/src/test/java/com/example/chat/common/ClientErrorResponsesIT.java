package com.example.chat.common;

import com.example.chat.auth.AppJwtService;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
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

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * SEC-17 — lỗi phía client phải trả đúng mã 4xx, không rơi xuống 500 kèm stack trace.
 * SEC-07 — các endpoint thử nghiệm {@code /api/test/*} đã bị gỡ.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Lỗi phía client trả đúng mã 4xx")
class ClientErrorResponsesIT {

    @Autowired private MockMvc mvc;
    @Autowired private AppJwtService jwt;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    private TaggedTestUsers users;
    private String signedInToken;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "cerr");
        String userId = users.create("alice");
        signedInToken = jwt.issue(userId, users.username("alice"));
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Nested
    @DisplayName("Request hỏng")
    class MalformedRequest {

        @Test
        @DisplayName("JSON hỏng vào endpoint công khai /api/auth/refresh → 400 VALIDATION_FAILED")
        void malformedJson_returns400() throws Exception {
            mvc.perform(post("/api/auth/refresh")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Content-Type text/plain cho endpoint nhận JSON → 415 UNSUPPORTED_MEDIA_TYPE")
        void wrongContentType_returns415() throws Exception {
            mvc.perform(post("/api/auth/refresh")
                            .contentType(MediaType.TEXT_PLAIN)
                            .content("x"))
                    .andExpect(status().isUnsupportedMediaType())
                    .andExpect(jsonPath("$.error").value("UNSUPPORTED_MEDIA_TYPE"));
        }

        @Test
        @DisplayName("Sai method (DELETE /api/auth/login) → 405 METHOD_NOT_ALLOWED")
        void wrongMethod_returns405() throws Exception {
            mvc.perform(delete("/api/auth/login"))
                    .andExpect(status().isMethodNotAllowed())
                    .andExpect(jsonPath("$.error").value("METHOD_NOT_ALLOWED"));
        }
    }

    @Nested
    @DisplayName("Đường dẫn không tồn tại")
    class UnknownPath {

        @Test
        @DisplayName("Đã đăng nhập, gọi đường dẫn không tồn tại → 404 NOT_FOUND")
        void unknownApiPath_returns404() throws Exception {
            mvc.perform(get("/api/khong-ton-tai")
                            .header("Authorization", "Bearer " + signedInToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }

        @Test
        @DisplayName("SEC-07: /api/test/token (cấp token Centrifugo cho userId bất kỳ) đã bị gỡ → 404")
        void removedTestTokenEndpoint_returns404() throws Exception {
            mvc.perform(get("/api/test/token")
                            .param("userId", "u_nguoi_khac")
                            .header("Authorization", "Bearer " + signedInToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("SEC-07: /api/test/publish (phát vào kênh bất kỳ) đã bị gỡ → 404")
        void removedTestPublishEndpoint_returns404() throws Exception {
            mvc.perform(post("/api/test/publish")
                            .param("channel", "chat:room:c_bat_ky")
                            .param("text", "rac")
                            .header("Authorization", "Bearer " + signedInToken))
                    .andExpect(status().isNotFound());
        }
    }
}
