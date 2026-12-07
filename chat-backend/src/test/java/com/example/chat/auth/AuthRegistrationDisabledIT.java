package com.example.chat.auth;

import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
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

@SpringBootTest(properties = {
        "app.auth.allow-registration=false",
        "app.auth.registration-secret=super-secret-key-123"
})
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("API Đăng ký bị vô hiệu hóa (AuthRegistrationDisabledIT)")
class AuthRegistrationDisabledIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;

    @BeforeEach
    void clean() {
        userJpa.deleteAll();
    }

    @Test
    @DisplayName("Đăng ký không có X-Admin-Secret -> Trả về 403 Forbidden")
    void register_noHeader_returns403() throws Exception {
        var body = Map.of("username", "bob", "password", "secret123", "displayName", "Bob");

        mvc.perform(post("/api/auth/register")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(body)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("REGISTRATION_DISABLED"))
                .andExpect(jsonPath("$.message").value("Tính năng tự đăng ký đã bị vô hiệu hóa."));

        assertThat(userJpa.existsByUsernameIgnoreCase("bob")).isFalse();
    }

    @Test
    @DisplayName("Đăng ký với X-Admin-Secret sai -> Trả về 403 Forbidden")
    void register_wrongSecret_returns403() throws Exception {
        var body = Map.of("username", "bob", "password", "secret123", "displayName", "Bob");

        mvc.perform(post("/api/auth/register")
                .header("X-Admin-Secret", "wrong-secret-key")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(body)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("REGISTRATION_DISABLED"));

        assertThat(userJpa.existsByUsernameIgnoreCase("bob")).isFalse();
    }

    @Test
    @DisplayName("Đăng ký với X-Admin-Secret đúng -> Trả về 200 OK")
    void register_correctSecret_returns200() throws Exception {
        var body = Map.of("username", "bob", "password", "secret123", "displayName", "Bob");

        mvc.perform(post("/api/auth/register")
                .header("X-Admin-Secret", "super-secret-key-123")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.username").value("bob"));

        assertThat(userJpa.existsByUsernameIgnoreCase("bob")).isTrue();
    }
}
