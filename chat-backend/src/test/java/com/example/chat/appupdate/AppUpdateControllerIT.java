package com.example.chat.appupdate;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEventEntity;
import com.example.chat.audit.AuditEventRepository;
import com.example.chat.audit.AuditSearchCriteria;
import com.example.chat.audit.AuditOutcome;
import com.example.chat.auth.AppJwtService;
import com.example.chat.auth.PasswordHasher;
import com.example.chat.common.task.BackgroundTaskEntity;
import com.example.chat.common.task.BackgroundTaskRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.example.chat.user.UserRole;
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

import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Kiểm tra & công bố bản phát hành app (AppUpdateControllerIT)")
class AppUpdateControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppReleaseJpaRepository releaseJpa;
    @Autowired private BackgroundTaskRepository backgroundTaskRepo;
    @Autowired private PasswordHasher hasher;
    @Autowired private AppJwtService jwtService;
    @Autowired private AuditEventRepository auditRepository;

    private String adminToken;
    private String normalUserToken;

    @BeforeEach
    void setup() {
        releaseJpa.deleteAll();
        backgroundTaskRepo.deleteAll();
        // Lớp này nằm ngoài package audit nên chỉ dùng API công khai: dọn mọi dòng tới hiện tại.
        auditRepository.deleteOlderThan(Instant.now().plusSeconds(60));

        // Không xoá toàn bộ users: các lớp test khác để lại hội thoại tham chiếu tới
        // user của họ, deleteAll() sẽ gãy vì khoá ngoại. Hai tài khoản dưới đây dùng
        // id riêng của lớp này nên lưu đè lại mỗi lần là đủ sạch.
        UserEntity admin = saveUser("u_appupd_admin", "appupd_admin", UserRole.ADMIN);
        adminToken = jwtService.issue(admin.getId(), admin.getUsername());

        UserEntity normal = saveUser("u_appupd_user", "appupd_user", UserRole.USER);
        normalUserToken = jwtService.issue(normal.getId(), normal.getUsername());
    }

    @Nested
    @DisplayName("GET /api/app/latest-version")
    class LatestVersion {

        @Test
        @DisplayName("Nền tảng chưa công bố bản nào → 204 NO CONTENT")
        void latestVersion_noReleasePublished_returns204() throws Exception {
            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "android")
                    .param("currentVersionCode", "2"))
                    .andExpect(status().isNoContent());
        }

        @Test
        @DisplayName("Máy đang chạy bản cũ hơn → updateAvailable = true kèm link tải")
        void latestVersion_olderClient_reportsUpdateAvailable() throws Exception {
            // given — đã công bố versionCode 3 cho Android
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            // when / then — máy đang chạy versionCode 2
            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "android")
                    .param("currentVersionCode", "2"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.latestVersionCode").value(3))
                    .andExpect(jsonPath("$.latestVersionName").value("1.1.0"))
                    .andExpect(jsonPath("$.updateAvailable").value(true))
                    .andExpect(jsonPath("$.updateRequired").value(false))
                    .andExpect(jsonPath("$.downloadUrl").value("https://tai.example.com/sync.apk"));
        }

        @Test
        @DisplayName("Máy đang chạy đúng bản mới nhất → updateAvailable = false")
        void latestVersion_upToDateClient_reportsNoUpdate() throws Exception {
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "android")
                    .param("currentVersionCode", "3"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.updateAvailable").value(false))
                    .andExpect(jsonPath("$.updateRequired").value(false));
        }

        @Test
        @DisplayName("Máy chạy bản thấp hơn minSupportedVersionCode → updateRequired = true")
        void latestVersion_belowMinSupported_reportsUpdateRequired() throws Exception {
            // given — bản 4 yêu cầu tối thiểu bản 3 (backend đã đổi API phá vỡ tương thích)
            publishAsAdmin("windows", "1.2.0", 4, 3, "https://tai.example.com/SYNC-Setup.exe");

            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "windows")
                    .param("currentVersionCode", "2"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.updateAvailable").value(true))
                    .andExpect(jsonPath("$.updateRequired").value(true));
        }

        @Test
        @DisplayName("Bản mới nhất là versionCode lớn nhất, không phải bản công bố sau cùng")
        void latestVersion_picksHighestVersionCodeNotNewestRow() throws Exception {
            // given — công bố bản 5 trước, rồi vá nóng bản 4 cho nhánh cũ sau
            publishAsAdmin("android", "1.3.0", 5, 0, "https://tai.example.com/v5.apk");
            publishAsAdmin("android", "1.2.1", 4, 0, "https://tai.example.com/v4.apk");

            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "android")
                    .param("currentVersionCode", "3"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.latestVersionCode").value(5));
        }

        @Test
        @DisplayName("Bản phát hành của nền tảng khác không rò sang → 204")
        void latestVersion_otherPlatformRelease_doesNotLeak() throws Exception {
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "ios")
                    .param("currentVersionCode", "2"))
                    .andExpect(status().isNoContent());
        }

        @Test
        @DisplayName("Không cần đăng nhập — app quá cũ phải báo được ở màn đăng nhập")
        void latestVersion_withoutToken_returns200() throws Exception {
            publishAsAdmin("macos", "1.1.0", 3, 0, "https://tai.example.com/sync.dmg");

            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "macos")
                    .param("currentVersionCode", "1"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.updateAvailable").value(true));
        }

        @Test
        @DisplayName("Nền tảng không hợp lệ → 400 VALIDATION_FAILED")
        void latestVersion_unknownPlatform_returns400() throws Exception {
            mvc.perform(get("/api/app/latest-version")
                    .param("platform", "symbian")
                    .param("currentVersionCode", "2"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }
    }

    @Nested
    @DisplayName("POST /api/app/releases")
    class PublishRelease {

        @Test
        @DisplayName("Admin công bố bản mới → 200 và lưu vào database")
        void publish_asAdmin_persistsRelease() throws Exception {
            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.platform").value("android"))
                    .andExpect(jsonPath("$.versionCode").value(3));

            assertThat(releaseJpa.existsByPlatformAndVersionCode("android", 3))
                    .as("bản phát hành phải được lưu để lần kiểm tra sau đọc lại được")
                    .isTrue();
        }

        @Test
        @DisplayName("Tài khoản thường công bố → 403 FORBIDDEN")
        void publish_asNormalUser_returns403() throws Exception {
            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + normalUserToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }

        @Test
        @DisplayName("Không có token → 401 UNAUTHENTICATED")
        void publish_withoutToken_returns401() throws Exception {
            mvc.perform(post("/api/app/releases")
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk"))))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Công bố lại versionCode đã có của cùng nền tảng → 409 CONFLICT")
        void publish_duplicateVersionCode_returns409() throws Exception {
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.1", 3, 0, "https://tai.example.com/sync-b.apk"))))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("CONFLICT"));
        }

        @Test
        @DisplayName("Cùng versionCode nhưng khác nền tảng → cho phép, mỗi nền tảng đánh số riêng")
        void publish_sameVersionCodeDifferentPlatform_isAllowed() throws Exception {
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "windows", "1.1.0", 3, 0, "https://tai.example.com/SYNC-Setup.exe"))))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("minSupportedVersionCode lớn hơn versionCode → 400, bản vừa công bố sẽ tự coi mình hết hỗ trợ")
        void publish_minSupportedAboveVersionCode_returns400() throws Exception {
            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.0", 3, 4, "https://tai.example.com/sync.apk"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Công bố bản Android → xếp hàng push báo bản mới")
        void publish_androidRelease_enqueuesUpdatePush() throws Exception {
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            assertThat(appReleasePushTasks())
                    .as("máy Android đang chạy bản cũ phải được đánh thức để biết có bản mới")
                    .hasSize(1);
        }

        @Test
        @DisplayName("Công bố bản Windows → KHÔNG xếp hàng push, desktop không có FCM")
        void publish_desktopRelease_doesNotEnqueuePush() throws Exception {
            publishAsAdmin("windows", "1.1.0", 3, 0, "https://tai.example.com/SYNC-Setup.exe");

            assertThat(appReleasePushTasks())
                    .as("không có đường đánh thức máy desktop từ xa — push sẽ chỉ là tác vụ chết")
                    .isEmpty();
        }

        @Test
        @DisplayName("iOS công bố không kèm link tải → 200, iOS chỉ đi qua TestFlight/App Store")
        void publish_iosWithoutDownloadUrl_isAllowed() throws Exception {
            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody("ios", "1.1.0", 3, 0, null))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.downloadUrl").doesNotExist());
        }
    }

    @Nested
    @DisplayName("048 — nhật ký kiểm toán khi công bố")
    class PublishAudit {

        @Test
        @DisplayName("Admin công bố → một dòng APP_RELEASE_PUBLISHED ghi nền tảng, phiên bản, đường tải")
        void publish_asAdmin_recordsReleaseInAuditLog() throws Exception {
            // FR-017
            publishAsAdmin("android", "1.4.0", 140, 120, "https://tai.example.com/vivi-1.4.0.apk");

            assertThat(auditEvents(AuditAction.APP_RELEASE_PUBLISHED))
                    .singleElement()
                    .satisfies(event -> {
                        assertThat(event.getActorUserId()).isEqualTo("u_appupd_admin");
                        assertThat(event.getOutcome()).isEqualTo(AuditOutcome.SUCCESS);
                        assertThat(event.getDetail()).isEqualTo(
                                "platform=android; version=1.4.0 (140); minSupported=120; url=https://tai.example.com/vivi-1.4.0.apk");
                    });
        }

        @Test
        @DisplayName("Công bố trùng versionCode bị 409 → không có dòng APP_RELEASE_PUBLISHED thứ hai")
        void publish_duplicate_notRecordedTwice() throws Exception {
            publishAsAdmin("android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk");

            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.1", 3, 0, "https://tai.example.com/sync-b.apk"))))
                    .andExpect(status().isConflict());

            assertThat(auditEvents(AuditAction.APP_RELEASE_PUBLISHED)).hasSize(1);
        }

        @Test
        @DisplayName("Tài khoản thường công bố → 403 + ADMIN_ACCESS_DENIED, không có APP_RELEASE_PUBLISHED")
        void publish_asNormalUser_recordsDenied() throws Exception {
            // FR-017
            mvc.perform(post("/api/app/releases")
                    .header("Authorization", "Bearer " + normalUserToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(releaseBody(
                            "android", "1.1.0", 3, 0, "https://tai.example.com/sync.apk"))))
                    .andExpect(status().isForbidden());

            assertThat(auditEvents(AuditAction.ADMIN_ACCESS_DENIED))
                    .singleElement()
                    .satisfies(event -> {
                        assertThat(event.getActorUserId()).isEqualTo("u_appupd_user");
                        assertThat(event.getDetail()).isEqualTo("POST /api/app/releases");
                    });
            assertThat(auditEvents(AuditAction.APP_RELEASE_PUBLISHED)).isEmpty();
        }
    }

    private List<AuditEventEntity> auditEvents(AuditAction action) {
        return auditRepository.search(new AuditSearchCriteria(action, null, null, null, null), 0, 100)
                .getContent();
    }

    private List<BackgroundTaskEntity> appReleasePushTasks() {
        return backgroundTaskRepo.findAll().stream()
                .filter(task -> AppReleasePushRunner.TASK_TYPE.equals(task.getTaskType()))
                .toList();
    }

    private void publishAsAdmin(String platform, String versionName, int versionCode,
                                int minSupported, String downloadUrl) throws Exception {
        mvc.perform(post("/api/app/releases")
                .header("Authorization", "Bearer " + adminToken)
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(
                        releaseBody(platform, versionName, versionCode, minSupported, downloadUrl))))
                .andExpect(status().isOk());
    }

    /** HashMap vì {@code Map.of} không nhận giá trị null — iOS công bố không có link tải. */
    private Map<String, Object> releaseBody(String platform, String versionName, int versionCode,
                                            int minSupported, String downloadUrl) {
        var body = new HashMap<String, Object>();
        body.put("platform", platform);
        body.put("versionName", versionName);
        body.put("versionCode", versionCode);
        body.put("minSupportedVersionCode", minSupported);
        body.put("downloadUrl", downloadUrl);
        return body;
    }

    private UserEntity saveUser(String id, String username, UserRole role) {
        var entity = new UserEntity(id, username, hasher.hash("secret123"), username, Instant.now());
        entity.setRole(role);
        return userJpa.save(entity);
    }
}
