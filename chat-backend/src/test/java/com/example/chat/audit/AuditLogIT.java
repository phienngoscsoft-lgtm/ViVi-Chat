package com.example.chat.audit;

import com.example.chat.auth.PasswordHasher;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.User;
import com.example.chat.user.UserJpaRepository;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UserRole;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Nhật ký kiểm toán (AuditLogIT)")
class AuditLogIT {

    private static final String PASSWORD = "matkhau123";
    private static final String BROWSER = "Mozilla/5.0 (Macintosh) ViViChat-Test";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserRepository userRepository;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PasswordHasher hasher;
    @Autowired private AuditEventJpaRepository auditJpa;
    @Autowired private AuditEventRepository auditRepository;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;

    @BeforeEach
    void clean() {
        auditJpa.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
    }

    private User createUser(String username) {
        return userRepository.save(username, hasher.hash(PASSWORD), username);
    }

    private User createAdmin(String username) {
        return userRepository.updateRole(createUser(username).id(), UserRole.ADMIN);
    }

    private ResultActions login(String username, String password) throws Exception {
        return mvc.perform(post("/api/auth/login")
                .header("User-Agent", BROWSER)
                .contentType(APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("username", username, "password", password))));
    }

    private String tokenOf(String username) throws Exception {
        var body = login(username, PASSWORD).andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
        return json.readTree(body).get("token").asText();
    }

    private List<AuditEventEntity> eventsOf(AuditAction action) {
        return auditJpa.findAll().stream().filter(e -> e.getAction() == action).toList();
    }

    @Nested
    @DisplayName("Ghi sự kiện")
    class Recording {

        @Test
        @DisplayName("Đăng nhập đúng → một dòng LOGIN_SUCCEEDED kèm người dùng, IP và thiết bị")
        void login_success_recorded() throws Exception {
            // FR-001, FR-002
            User alice = createUser("alice");

            login("alice", PASSWORD).andExpect(status().isOk());

            var events = eventsOf(AuditAction.LOGIN_SUCCEEDED);
            assertThat(events).hasSize(1);
            var event = events.get(0);
            assertThat(event.getActorUserId()).isEqualTo(alice.id());
            assertThat(event.getActorUsername()).isEqualTo("alice");
            assertThat(event.getOutcome()).isEqualTo(AuditOutcome.SUCCESS);
            assertThat(event.getIpAddress()).isEqualTo("127.0.0.1");
            assertThat(event.getUserAgent()).isEqualTo(BROWSER);
        }

        @Test
        @DisplayName("Đăng nhập sai → LOGIN_FAILED vẫn được lưu dù giao dịch đăng nhập bị huỷ, không chứa mật khẩu")
        void login_failure_recordedWithoutPassword() throws Exception {
            // FR-003, FR-004
            createUser("alice");

            login("alice", "sai-mat-khau-bi-mat").andExpect(status().isUnauthorized());

            var events = eventsOf(AuditAction.LOGIN_FAILED);
            assertThat(events).hasSize(1);
            var event = events.get(0);
            assertThat(event.getActorUsername()).isEqualTo("alice");
            assertThat(event.getOutcome()).isEqualTo(AuditOutcome.FAILURE);
            assertThat(event.getDetail()).isEqualTo("UNAUTHENTICATED");
            assertThat(auditJpa.findAll())
                    .as("không dòng nhật ký nào được chứa mật khẩu đã gõ")
                    .noneMatch(e -> String.valueOf(e.getDetail()).contains("sai-mat-khau-bi-mat"));
        }

        @Test
        @DisplayName("Tự đổi mật khẩu → PASSWORD_CHANGED")
        void changePassword_recorded() throws Exception {
            createUser("alice");
            String token = tokenOf("alice");

            mvc.perform(put("/api/auth/change-password")
                            .header("Authorization", "Bearer " + token)
                            .contentType(APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("oldPassword", PASSWORD, "newPassword", "matkhaumoi456"))))
                    .andExpect(status().isOk());

            assertThat(eventsOf(AuditAction.PASSWORD_CHANGED)).hasSize(1);
        }

        @Test
        @DisplayName("Admin đặt lại mật khẩu → USER_PASSWORD_RESET với người làm là admin, đối tượng là nhân viên")
        void adminResetPassword_recordedWithActorAndTarget() throws Exception {
            User admin = createAdmin("quantri");
            User bob = createUser("bob");
            String adminToken = tokenOf("quantri");

            mvc.perform(post("/api/users/" + bob.id() + "/reset-password")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            var events = eventsOf(AuditAction.USER_PASSWORD_RESET);
            assertThat(events).hasSize(1);
            assertThat(events.get(0).getActorUserId()).isEqualTo(admin.id());
            assertThat(events.get(0).getActorUsername()).isEqualTo("quantri");
            assertThat(events.get(0).getTargetUserId()).isEqualTo(bob.id());
            assertThat(events.get(0).getTargetLabel()).isEqualTo("bob");
        }

        @Test
        @DisplayName("Admin cấp quyền → USER_ROLE_CHANGED ghi rõ quyền cũ → mới")
        void adminGrantRole_recordedWithDetail() throws Exception {
            createAdmin("quantri");
            User bob = createUser("bob");
            String adminToken = tokenOf("quantri");

            mvc.perform(put("/api/users/" + bob.id() + "/role")
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(APPLICATION_JSON)
                            .content("{\"role\":\"ADMIN\"}"))
                    .andExpect(status().isOk());

            assertThat(eventsOf(AuditAction.USER_ROLE_CHANGED))
                    .singleElement()
                    .extracting(AuditEventEntity::getDetail)
                    .isEqualTo("USER → ADMIN");
        }

        @Test
        @DisplayName("Người thường gọi API đặt lại mật khẩu bị 403 → không có dòng USER_PASSWORD_RESET")
        void forbiddenAdminAction_notRecordedAsSuccess() throws Exception {
            createUser("alice");
            User bob = createUser("bob");
            String aliceToken = tokenOf("alice");

            mvc.perform(post("/api/users/" + bob.id() + "/reset-password")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden());

            assertThat(eventsOf(AuditAction.USER_PASSWORD_RESET)).isEmpty();
        }
    }

    @Nested
    @DisplayName("GET /api/audit-events")
    class Query {

        @Test
        @DisplayName("Admin xem → sự kiện mới nhất trước, có tổng số")
        void list_admin_newestFirst() throws Exception {
            // FR-005
            createAdmin("quantri");
            createUser("alice");
            login("alice", "sai").andExpect(status().isUnauthorized());
            String adminToken = tokenOf("quantri");

            mvc.perform(get("/api/audit-events").header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.total").value(2))
                    .andExpect(jsonPath("$.items[0].action").value("LOGIN_SUCCEEDED"))
                    .andExpect(jsonPath("$.items[1].action").value("LOGIN_FAILED"))
                    .andExpect(jsonPath("$.items[1].actorUsername").value("alice"));
        }

        @Test
        @DisplayName("Lọc theo loại sự kiện → chỉ còn loại đó")
        void list_filterByAction() throws Exception {
            createAdmin("quantri");
            createUser("alice");
            login("alice", "sai").andExpect(status().isUnauthorized());
            String adminToken = tokenOf("quantri");

            mvc.perform(get("/api/audit-events").param("action", "LOGIN_FAILED")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.total").value(1))
                    .andExpect(jsonPath("$.items[0].action").value("LOGIN_FAILED"));
        }

        @Test
        @DisplayName("Người dùng thường → 403")
        void list_nonAdmin_returns403() throws Exception {
            // FR-006
            createUser("alice");
            String token = tokenOf("alice");

            mvc.perform(get("/api/audit-events").header("Authorization", "Bearer " + token))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Thiếu token → 401")
        void list_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/audit-events")).andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Loại sự kiện không tồn tại → 400 VALIDATION_FAILED")
        void list_unknownAction_returns400() throws Exception {
            createAdmin("quantri");
            String adminToken = tokenOf("quantri");

            mvc.perform(get("/api/audit-events").param("action", "DROP_TABLE")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }
    }

    @Nested
    @DisplayName("048 — dấu vết của thao tác quản trị")
    class AdminTrail {

        @Test
        @DisplayName("Admin xem nhật ký có lọc → một dòng AUDIT_LOG_VIEWED ghi người xem và bộ lọc")
        void viewAuditLog_recordsViewerAndFilter() throws Exception {
            // FR-017: người đọc nhật ký cũng để lại dấu vết
            User admin = createAdmin("quantri");
            String adminToken = tokenOf("quantri");

            mvc.perform(get("/api/audit-events").param("action", "LOGIN_FAILED").param("offset", "50")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(eventsOf(AuditAction.AUDIT_LOG_VIEWED))
                    .singleElement()
                    .satisfies(event -> {
                        assertThat(event.getActorUserId()).isEqualTo(admin.id());
                        assertThat(event.getActorUsername()).isEqualTo("quantri");
                        assertThat(event.getOutcome()).isEqualTo(AuditOutcome.SUCCESS);
                        assertThat(event.getDetail()).isEqualTo("action=LOGIN_FAILED; offset=50; limit=50");
                    });
        }

        @Test
        @DisplayName("Admin xem hai trang → hai dòng AUDIT_LOG_VIEWED, mỗi truy vấn một dòng")
        void viewAuditLogTwice_recordsEachQuery() throws Exception {
            // FR-017 (Clarification): không gộp
            createAdmin("quantri");
            String adminToken = tokenOf("quantri");

            mvc.perform(get("/api/audit-events").header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());
            mvc.perform(get("/api/audit-events").param("offset", "50").header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(eventsOf(AuditAction.AUDIT_LOG_VIEWED)).hasSize(2);
        }

        @Test
        @DisplayName("Người thường xem nhật ký → 403 + ADMIN_ACCESS_DENIED ghi người gọi và METHOD /path")
        void nonAdminViewsAuditLog_recordsDenied() throws Exception {
            // FR-017: lần thử bị từ chối vẫn để lại dấu vết dù giao dịch bị huỷ
            User alice = createUser("alice");
            String token = tokenOf("alice");

            mvc.perform(get("/api/audit-events").param("action", "LOGIN_FAILED")
                            .header("Authorization", "Bearer " + token))
                    .andExpect(status().isForbidden());

            assertThat(eventsOf(AuditAction.ADMIN_ACCESS_DENIED))
                    .singleElement()
                    .satisfies(event -> {
                        assertThat(event.getActorUserId()).isEqualTo(alice.id());
                        assertThat(event.getOutcome()).isEqualTo(AuditOutcome.FAILURE);
                        assertThat(event.getDetail())
                                .as("chỉ METHOD và đường dẫn, không kèm query string")
                                .isEqualTo("GET /api/audit-events");
                    });
            assertThat(eventsOf(AuditAction.AUDIT_LOG_VIEWED)).isEmpty();
        }

        @Test
        @DisplayName("Người thường đặt lại mật khẩu người khác → 403 + ADMIN_ACCESS_DENIED")
        void nonAdminResetsPassword_recordsDenied() throws Exception {
            // FR-017, FR-018
            createUser("alice");
            User bob = createUser("bob");
            String aliceToken = tokenOf("alice");

            mvc.perform(post("/api/users/" + bob.id() + "/reset-password")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isForbidden());

            assertThat(eventsOf(AuditAction.ADMIN_ACCESS_DENIED))
                    .singleElement()
                    .extracting(AuditEventEntity::getDetail)
                    .isEqualTo("POST /api/users/" + bob.id() + "/reset-password");
        }

        @Test
        @DisplayName("Thiếu token khi gọi API quản trị → 401, không ghi ADMIN_ACCESS_DENIED")
        void missingToken_notRecorded() throws Exception {
            // Clarification: yêu cầu thiếu/sai đăng nhập không tính là lần thử quản trị
            mvc.perform(get("/api/audit-events")).andExpect(status().isUnauthorized());

            assertThat(eventsOf(AuditAction.ADMIN_ACCESS_DENIED)).isEmpty();
        }

        @Test
        @DisplayName("Admin cố xoá hoặc sửa nhật ký qua API → không có đường nào làm được, dòng vẫn còn")
        void deleteOrUpdateAuditLog_notPossible() throws Exception {
            // FR-020
            createAdmin("quantri");
            String adminToken = tokenOf("quantri");
            long before = auditJpa.count();

            int deleteStatus = mvc.perform(delete("/api/audit-events").header("Authorization", "Bearer " + adminToken))
                    .andReturn().getResponse().getStatus();
            int putStatus = mvc.perform(put("/api/audit-events/1").header("Authorization", "Bearer " + adminToken)
                            .contentType(APPLICATION_JSON).content("{}"))
                    .andReturn().getResponse().getStatus();

            assertThat(deleteStatus).as("DELETE /api/audit-events").isIn(404, 405);
            assertThat(putStatus).as("PUT /api/audit-events/1").isIn(404, 405);
            assertThat(auditJpa.count()).isEqualTo(before);
        }
    }

    @Nested
    @DisplayName("Giữ và dọn nhật ký")
    class Retention {

        @Test
        @DisplayName("Dòng cũ hơn thời hạn giữ bị dọn, dòng mới hơn còn nguyên")
        void retentionJob_deletesOnlyExpiredEvents() {
            // FR-007
            Instant now = Instant.parse("2027-06-01T00:00:00Z");
            auditRepository.append(eventAt(now.minus(Duration.ofDays(401))));
            auditRepository.append(eventAt(now.minus(Duration.ofDays(10))));
            var job = new AuditRetentionJob(auditRepository, new AuditProperties(400),
                    Clock.fixed(now, java.time.ZoneOffset.UTC));

            job.deleteExpiredEvents();

            assertThat(auditJpa.findAll())
                    .singleElement()
                    .extracting(AuditEventEntity::getOccurredAt)
                    .isEqualTo(now.minus(Duration.ofDays(10)));
        }

        @Test
        @DisplayName("Cấu hình dưới 365 ngày → vẫn giữ tối thiểu 365 ngày")
        void properties_belowLegalMinimum_raisedTo365() {
            assertThat(new AuditProperties(30).retentionDays()).isEqualTo(365);
            assertThat(new AuditProperties(0).retentionDays()).isEqualTo(400);
        }

        private AuditEventEntity eventAt(Instant occurredAt) {
            return new AuditEventEntity(occurredAt, AuditAction.LOGIN_SUCCEEDED, AuditOutcome.SUCCESS,
                    "u_x", "x", null, null, null, null, null);
        }
    }
}
