package com.example.chat.user;

import com.example.chat.auth.AppJwtService;
import com.example.chat.auth.PasswordHasher;
import com.example.chat.auth.PasswordChangeEnforcementFilter;
import com.example.chat.auth.AccountStatusEnforcementFilter;
import com.example.chat.auth.RefreshTokenJpaRepository;
import com.example.chat.auth.SessionRevocationAlertRunner;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.task.BackgroundTaskEntity;
import com.example.chat.common.task.BackgroundTaskRepository;
import com.example.chat.notification.DeviceTokenEntity;
import com.example.chat.notification.DeviceTokenJpaRepository;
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
import org.springframework.test.web.servlet.ResultActions;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import reactor.core.publisher.Mono;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Luồng "nhân viên quên mật khẩu": admin đặt lại hộ → nhân viên đăng nhập bằng mật
 * khẩu tạm → bị chặn ở mọi API cho tới khi tự đổi mật khẩu.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Đặt lại mật khẩu hộ và buộc đổi (AdminResetPasswordIT)")
class AdminResetPasswordIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private RefreshTokenJpaRepository refreshTokenJpa;
    @Autowired private PasswordHasher hasher;
    @Autowired private AppJwtService jwtService;
    @Autowired private DeviceTokenJpaRepository deviceTokenJpa;
    @Autowired private BackgroundTaskRepository backgroundTaskRepository;

    /** Realtime không chạy trong test; chỉ cần biết thao tác thu hồi có ngắt kết nối hay không. */
    @MockBean private CentrifugoClient centrifugoClient;

    private String adminToken;
    private String aliceToken;

    @BeforeEach
    void setup() {
        refreshTokenJpa.deleteAll();
        deviceTokenJpa.deleteAll();
        userJpa.deleteAll();

        var admin = saveUser("u_admin", "admin", "admin123", UserRole.ADMIN);
        adminToken = jwtService.issue(admin.getId(), admin.getUsername());
        var alice = saveUser("u_alice", "alice", "secret123", UserRole.USER);
        aliceToken = jwtService.issue(alice.getId(), alice.getUsername());

        when(centrifugoClient.disconnect(anyString())).thenReturn(Mono.just(Map.of()));
        // Đổi hồ sơ qua PUT /api/users/{id} cũng phát tin (DisplayNameChangePropagator);
        // mock phải trả Mono rỗng, nếu không nhánh đó ngã vì null.
        when(centrifugoClient.publish(anyString(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("POST /api/users/{userId}/reset-password")
    class ResetPassword {

        @Test
        @DisplayName("Tài khoản thường → 403 Forbidden, mật khẩu nạn nhân không đổi")
        void reset_normalUser_returns403() throws Exception {
            mvc.perform(post("/api/users/u_admin/reset-password")
                    .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden());

            var admin = userJpa.findById("u_admin").orElseThrow();
            assertThat(hasher.matches("admin123", admin.getPasswordHash())).isTrue();
        }

        @Test
        @DisplayName("Admin đặt lại → 200 + mật khẩu tạm dùng đăng nhập được ngay")
        void reset_admin_returnsWorkingTemporaryPassword() throws Exception {
            String temporaryPassword = resetPasswordOf("u_alice");

            assertThat(temporaryPassword).hasSizeGreaterThanOrEqualTo(8);
            login("alice", temporaryPassword)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.user.mustChangePassword").value(true));
        }

        @Test
        @DisplayName("Mật khẩu cũ hết hiệu lực ngay sau khi đặt lại")
        void reset_invalidatesOldPassword() throws Exception {
            resetPasswordOf("u_alice");

            login("alice", "secret123").andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Mọi phiên đang mở của người đó bị thu hồi (xoá refresh token)")
        void reset_revokesRefreshTokens() throws Exception {
            // given — Alice đang đăng nhập ở một thiết bị
            login("alice", "secret123").andExpect(status().isOk());
            assertThat(refreshTokenJpa.findAllByUserIdOrderByCreatedAtAsc("u_alice")).isNotEmpty();

            // when — admin đặt lại mật khẩu
            resetPasswordOf("u_alice");

            // then — không còn refresh token nào để thiết bị cũ gia hạn phiên
            assertThat(refreshTokenJpa.findAllByUserIdOrderByCreatedAtAsc("u_alice")).isEmpty();
        }

        @Test
        @DisplayName("Hai lần đặt lại liên tiếp sinh hai mật khẩu khác nhau")
        void reset_twice_generatesDifferentPasswords() throws Exception {
            assertThat(resetPasswordOf("u_alice")).isNotEqualTo(resetPasswordOf("u_alice"));
        }

        @Test
        @DisplayName("Người dùng không tồn tại → 404 NOT_FOUND")
        void reset_unknownUser_returns404() throws Exception {
            mvc.perform(post("/api/users/u_ghost/reset-password")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("Buộc đổi mật khẩu sau khi đăng nhập bằng mật khẩu tạm")
    class ForcedPasswordChange {

        @Test
        @DisplayName("Gọi API thường → 403 PASSWORD_CHANGE_REQUIRED")
        void temporaryPassword_blocksRegularApi() throws Exception {
            String token = loginWithTemporaryPassword();

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + token))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error")
                            .value(PasswordChangeEnforcementFilter.ERROR_CODE));
        }

        @Test
        @DisplayName("GET /api/me vẫn gọi được để client biết mình là ai")
        void temporaryPassword_allowsMe() throws Exception {
            String token = loginWithTemporaryPassword();

            mvc.perform(get("/api/me").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mustChangePassword").value(true));
        }

        @Test
        @DisplayName("Đổi mật khẩu xong → cờ tắt, token mới dùng được API thường")
        void changePassword_clearsFlagAndUnblocks() throws Exception {
            String temporaryPassword = resetPasswordOf("u_alice");
            String token = tokenFromLogin("alice", temporaryPassword);

            var body = Map.of("oldPassword", temporaryPassword, "newPassword", "mypassword123");
            var response = mvc.perform(put("/api/auth/change-password")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.user.mustChangePassword").value(false))
                    .andReturn();

            String newToken = json.readTree(response.getResponse().getContentAsString())
                    .get("token").asText();
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + newToken))
                    .andExpect(status().isOk());
            assertThat(userJpa.findById("u_alice").orElseThrow().isMustChangePassword()).isFalse();
        }

        @Test
        @DisplayName("Admin đổi mật khẩu hộ qua PUT /api/users/{id} cũng bật cờ buộc đổi")
        void adminSetPasswordManually_alsoRequiresChange() throws Exception {
            var body = Map.of("displayName", "Alice", "password", "tempbyadmin1");
            mvc.perform(put("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk());

            login("alice", "tempbyadmin1")
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.user.mustChangePassword").value(true));
        }

        @Test
        @DisplayName("Người dùng bình thường không bị chặn")
        void normalUser_isNotBlocked() throws Exception {
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Đặt lại mật khẩu chấm dứt phiên đang mở trên mọi thiết bị")
    class ResetEndsEverySession {

        @Test
        @DisplayName("Access token phát trước lúc đặt lại → 403 SESSION_REVOKED")
        void reset_previouslyIssuedAccessToken_isRejected() throws Exception {
            // given — thiết bị của Alice đang cầm access token còn hạn
            waitForNextSecond();
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // when — admin đặt lại mật khẩu hộ
            resetPasswordOf("u_alice");

            // then — chính token đó chết ngay, không phải đợi hết TTL (cấu hình thật: 7 ngày)
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error")
                            .value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE));
        }

        @Test
        @DisplayName("Đăng xuất vẫn gọi được bằng token đã thu hồi → máy người dùng dọn sạch phiên")
        void reset_logout_stillAllowed() throws Exception {
            waitForNextSecond();
            resetPasswordOf("u_alice");

            mvc.perform(post("/api/auth/logout")
                    .header("Authorization", "Bearer " + aliceToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("refreshToken", "khong-ton-tai"))))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Đăng nhập lại bằng mật khẩu tạm → token mới không bị mốc thu hồi chặn")
        void reset_tokenIssuedAfterReset_works() throws Exception {
            String token = tokenFromLogin("alice", resetPasswordOf("u_alice"));

            mvc.perform(get("/api/me").header("Authorization", "Bearer " + token))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Kết nối realtime đang mở bị ngắt ngay")
        void reset_realtimeConnections_areDisconnected() throws Exception {
            resetPasswordOf("u_alice");

            verify(centrifugoClient).disconnect("u_alice");
        }

        @Test
        @DisplayName("Admin đặt mật khẩu qua PUT /api/users/{id} cũng thu hồi token cũ")
        void adminSetPasswordManually_alsoRevokesAccessTokens() throws Exception {
            waitForNextSecond();

            var body = Map.of("displayName", "Alice", "password", "tempbyadmin1");
            mvc.perform(put("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error")
                            .value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE));
        }

        @Test
        @DisplayName("Chính chủ đổi mật khẩu → token cũ ở thiết bị khác chết, token vừa phát vẫn sống")
        void changePassword_revokesOtherDevicesButKeepsNewToken() throws Exception {
            // given — Alice đang đăng nhập trên hai thiết bị, cùng dùng aliceToken
            waitForNextSecond();
            String tokenOnPhone = tokenFromLogin("alice", "secret123");

            // when — Alice đổi mật khẩu trên máy tính
            var body = Map.of("oldPassword", "secret123", "newPassword", "mypassword123");
            var response = mvc.perform(put("/api/auth/change-password")
                    .header("Authorization", "Bearer " + tokenOnPhone)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();
            String newToken = json.readTree(response.getResponse().getContentAsString())
                    .get("token").asText();

            // then — token phát trước đó chết, token vừa nhận dùng được ngay
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error")
                            .value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE));
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + newToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Mở khoá kèm mật khẩu mới cho tài khoản đang hoạt động → token cũ cũng bị thu hồi")
        void reactivateWithPassword_activeAccount_revokesAccessTokens() throws Exception {
            // given — Alice chưa từng bị khoá, đang dùng app bình thường
            waitForNextSecond();

            // when — admin dùng hộp thoại mở khoá để đặt mật khẩu mới cho cô ấy
            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("password", "tempbyadmin1"))))
                    .andExpect(status().isOk());

            // then — phiên mở bằng mật khẩu cũ chết như mọi lối đổi mật khẩu khác
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error")
                            .value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE));
        }
    }

    @Nested
    @DisplayName("Máy bị đăng xuất biết vì sao và thôi nhận push")
    class RevokedDeviceIsToldWhy {

        @Test
        @DisplayName("Admin đặt lại → 403 kèm revocationReason PASSWORD_RESET và thời điểm thu hồi")
        void reset_revokedTokenResponse_carriesReasonAndTime() throws Exception {
            waitForNextSecond();
            resetPasswordOf("u_alice");

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE))
                    .andExpect(jsonPath("$.revocationReason").value("PASSWORD_RESET"))
                    .andExpect(jsonPath("$.revokedAt").isNotEmpty());
        }

        @Test
        @DisplayName("Chính chủ đổi mật khẩu → máy khác nhận 403 kèm revocationReason PASSWORD_CHANGED")
        void changePassword_otherDeviceResponse_carriesPasswordChanged() throws Exception {
            waitForNextSecond();
            String tokenOnLaptop = tokenFromLogin("alice", "secret123");

            mvc.perform(put("/api/auth/change-password")
                    .header("Authorization", "Bearer " + tokenOnLaptop)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(
                            Map.of("oldPassword", "secret123", "newPassword", "mypassword123"))))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.revocationReason").value("PASSWORD_CHANGED"));
        }

        @Test
        @DisplayName("Đặt lại mật khẩu → gỡ mọi máy nhận push của người đó, máy người khác giữ nguyên")
        void reset_removesOnlyTargetsPushDevices() throws Exception {
            // given — Alice có điện thoại và máy tính bảng, admin có điện thoại
            registerDevice("u_alice", "fcm-alice-phone-" + UUID.randomUUID());
            registerDevice("u_alice", "fcm-alice-tablet-" + UUID.randomUUID());
            registerDevice("u_admin", "fcm-admin-phone-" + UUID.randomUUID());

            // when
            resetPasswordOf("u_alice");

            // then — máy đã bị đăng xuất không còn nhận nội dung tin nhắn qua push
            assertThat(deviceTokenJpa.findByUserId("u_alice")).isEmpty();
            assertThat(deviceTokenJpa.findByUserId("u_admin"))
                    .as("máy của người khác không liên quan tới lần thu hồi này")
                    .hasSize(1);
        }

        @Test
        @DisplayName("Đặt lại mật khẩu → xếp hàng push cảnh báo tới đúng các máy vừa bị gỡ")
        void reset_enqueuesSecurityAlertForRemovedDevices() throws Exception {
            String alicePhone = "fcm-alice-phone-" + UUID.randomUUID();
            registerDevice("u_alice", alicePhone);

            resetPasswordOf("u_alice");

            assertThat(securityAlertTasksMentioning(alicePhone))
                    .singleElement()
                    .satisfies(task -> assertThat(task.getPayload()).contains("PASSWORD_RESET"));
        }

        @Test
        @DisplayName("Khoá tài khoản → gỡ máy nhận push nhưng không gửi cảnh báo (khoá cố ý im lặng)")
        void deactivate_removesDevicesWithoutAlert() throws Exception {
            String alicePhone = "fcm-alice-phone-" + UUID.randomUUID();
            registerDevice("u_alice", alicePhone);

            mvc.perform(delete("/api/users/u_alice").header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(deviceTokenJpa.findByUserId("u_alice")).isEmpty();
            assertThat(securityAlertTasksMentioning(alicePhone)).isEmpty();
        }
    }

    // ----- helpers -----

    /**
     * Chờ sang giây kế tiếp trước khi thu hồi phiên.
     *
     * <p>{@code iat} của JWT chỉ có độ phân giải giây, nên token phát trong đúng giây
     * diễn ra thao tác thu hồi cố tình KHÔNG bị chặn — đó là cách giữ cho token phát
     * lại ngay sau khi đổi mật khẩu vẫn sống (xem {@link AccountStatus}). Test phải
     * bước qua ranh giới giây thì "token cũ" mới thật sự là cũ.
     */
    private void waitForNextSecond() throws InterruptedException {
        Thread.sleep(1000 - (System.currentTimeMillis() % 1000) + 5);
    }


    private void registerDevice(String userId, String fcmToken) {
        deviceTokenJpa.save(new DeviceTokenEntity(fcmToken, userId, "android", Instant.now()));
    }

    /**
     * Tác vụ push cảnh báo có nhắc tới token này. DB test dùng chung giữa các lần chạy
     * nên phải lọc theo token riêng của test, không đếm theo loại tác vụ.
     */
    private List<BackgroundTaskEntity> securityAlertTasksMentioning(String fcmToken) {
        return backgroundTaskRepository.findAll().stream()
                .filter(task -> SessionRevocationAlertRunner.TASK_TYPE.equals(task.getTaskType()))
                .filter(task -> task.getPayload().contains(fcmToken))
                .toList();
    }

    private UserEntity saveUser(String id, String username, String rawPassword, UserRole role) {
        var entity = new UserEntity(id, username, hasher.hash(rawPassword), username, Instant.now());
        entity.setRole(role);
        return userJpa.save(entity);
    }

    /** Admin đặt lại mật khẩu của {@code userId} và trả về mật khẩu tạm nhận được. */
    private String resetPasswordOf(String userId) throws Exception {
        var response = mvc.perform(post("/api/users/" + userId + "/reset-password")
                .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(response.getResponse().getContentAsString())
                .get("temporaryPassword").asText();
    }

    private String loginWithTemporaryPassword() throws Exception {
        return tokenFromLogin("alice", resetPasswordOf("u_alice"));
    }

    private String tokenFromLogin(String username, String password) throws Exception {
        var response = login(username, password).andExpect(status().isOk()).andReturn();
        return json.readTree(response.getResponse().getContentAsString()).get("token").asText();
    }

    private ResultActions login(String username, String password) throws Exception {
        return mvc.perform(post("/api/auth/login")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(
                        Map.of("username", username, "password", password))));
    }
}
