package com.example.chat.auth;

import com.example.chat.license.LicenseCheckerService;
import com.example.chat.license.LicenseSeatGuard;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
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

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Hạn mức người dùng chỉ có giá trị khi chạy từ JAR đóng gói, nên trong test phải
 * giả lập {@link LicenseCheckerService} để dựng được tình huống "license cho phép
 * đúng 1 người dùng".
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("POST /api/auth/register — hạn mức người dùng của license")
class AuthRegistrationLicenseLimitIT {

    private static final int LICENSE_USER_LIMIT = 1;

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;

    @MockBean private LicenseCheckerService licenseChecker;

    @BeforeEach
    void setUp() {
        userJpa.deleteAll();
        when(licenseChecker.currentUserLimit()).thenReturn(Optional.of(LICENSE_USER_LIMIT));
    }

    @Test
    @DisplayName("Còn chỗ trong hạn mức → đăng ký thành công")
    void register_withinLicenseLimit_returns200() throws Exception {
        var newUser = Map.of("username", "nhanvien1", "password", "secret123", "displayName", "Nhân viên 1");

        mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(newUser)))
                .andExpect(status().isOk());

        assertThat(userJpa.count()).isEqualTo(1);
    }

    @Test
    @DisplayName("Đã dùng hết hạn mức → 403 LICENSE_USER_LIMIT_REACHED và không tạo thêm tài khoản")
    void register_licenseLimitReached_returns403() throws Exception {
        // given — hạn mức 1 người dùng và đã có đúng 1 tài khoản
        registerUser("nhanvien1");

        // when / then
        var secondUser = Map.of("username", "nhanvien2", "password", "secret123", "displayName", "Nhân viên 2");
        mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(secondUser)))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value(LicenseSeatGuard.LIMIT_REACHED_CODE));

        assertThat(userJpa.count())
                .as("tài khoản vượt hạn mức không được ghi vào CSDL")
                .isEqualTo(1);
    }

    @Test
    @DisplayName("License không giới hạn số người dùng → đăng ký vượt số cũ vẫn được")
    void register_noLicenseLimit_returns200() throws Exception {
        when(licenseChecker.currentUserLimit()).thenReturn(Optional.empty());
        registerUser("nhanvien1");

        var secondUser = Map.of("username", "nhanvien2", "password", "secret123", "displayName", "Nhân viên 2");
        mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(secondUser)))
                .andExpect(status().isOk());

        assertThat(userJpa.count()).isEqualTo(2);
    }

    private void registerUser(String username) throws Exception {
        var body = Map.of("username", username, "password", "secret123", "displayName", username);
        mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk());
    }
}
