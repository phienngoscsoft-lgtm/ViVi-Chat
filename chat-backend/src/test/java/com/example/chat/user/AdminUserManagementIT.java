package com.example.chat.user;

import com.example.chat.auth.AppJwtService;
import com.example.chat.auth.PasswordHasher;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.Map;

import reactor.core.publisher.Mono;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Quản lý người dùng bởi Admin (AdminUserManagementIT)")
class AdminUserManagementIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PasswordHasher hasher;
    @Autowired private AppJwtService jwtService;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private JdbcTemplate jdbc;

    /** Realtime không chạy trong test; chỉ cần biết thao tác khoá có gọi ngắt kết nối hay không. */
    @MockBean private CentrifugoClient centrifugoClient;

    private String adminToken;
    private String normalUserToken;

    @BeforeEach
    void setup() {
        // Dọn theo thứ tự con→cha: messages tham chiếu users(sender_id) NO ACTION nên
        // phải xoá trước khi xoá users (DB-02), tránh FK chặn userJpa.deleteAll().
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        UserEntity admin = saveUser("u_admin", "admin", "admin123", "System Admin", UserRole.ADMIN);
        adminToken = jwtService.issue(admin.getId(), admin.getUsername());

        UserEntity normal = saveUser("u_alice", "alice", "secret123", "Alice", UserRole.USER);
        normalUserToken = jwtService.issue(normal.getId(), normal.getUsername());

        when(centrifugoClient.disconnect(anyString())).thenReturn(Mono.just(Map.of()));
        // Đổi hồ sơ cũng phát tin qua Centrifugo (DisplayNameChangePropagator) —
        // mock phải trả Mono rỗng, nếu không nhánh đó ngã vì null.
        when(centrifugoClient.publish(anyString(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("Kiểm soát quyền truy cập")
    class AccessControl {

        @Test
        @DisplayName("GET /api/users không có token → 401 Unauthorized")
        void listUsers_unauthenticated_returns401() throws Exception {
            mvc.perform(get("/api/users"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("GET /api/users bằng tài khoản thường → 403 FORBIDDEN")
        void listUsers_normalUser_returns403() throws Exception {
            mvc.perform(get("/api/users").header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }

        @Test
        @DisplayName("Quyền xét theo cột role, không theo username: user tên 'admin' nhưng role USER → 403")
        void listUsers_usernameAdminButRoleUser_returns403() throws Exception {
            // given — đổi tên tài khoản thường thành "admin", tài khoản quản trị đổi tên khác
            userJpa.deleteAll();
            var impostor = saveUser("u_impostor", "admin", "secret123", "Kẻ mạo danh", UserRole.USER);

            // when / then — mang đúng username 'admin' vẫn không có quyền
            mvc.perform(get("/api/users")
                    .header("Authorization", "Bearer " + jwtService.issue(impostor.getId(), impostor.getUsername())))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }

        @Test
        @DisplayName("Admin đổi tên khác 'admin' vẫn giữ quyền → 200")
        void listUsers_adminWithOtherUsername_returns200() throws Exception {
            var renamedAdmin = saveUser("u_boss", "boss", "secret123", "Sếp", UserRole.ADMIN);

            mvc.perform(get("/api/users")
                    .header("Authorization", "Bearer " + jwtService.issue(renamedAdmin.getId(), renamedAdmin.getUsername())))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Admin đã bị khoá không còn quyền quản trị → 403")
        void listUsers_deactivatedAdmin_returns403() throws Exception {
            var lockedAdmin = saveUser("u_locked_admin", "olddadmin", "secret123", "Admin cũ", UserRole.ADMIN);
            lockedAdmin.setDeactivatedAt(Instant.now());
            userJpa.save(lockedAdmin);

            mvc.perform(get("/api/users")
                    .header("Authorization", "Bearer " + jwtService.issue(lockedAdmin.getId(), lockedAdmin.getUsername())))
                    .andExpect(status().isForbidden());
        }
    }

    @Nested
    @DisplayName("GET /api/users — danh sách phân trang")
    class ListUsers {

        @Test
        @DisplayName("Mặc định chỉ trả tài khoản đang hoạt động, kèm tổng số")
        void listUsers_default_returnsActiveOnlyWithTotal() throws Exception {
            deactivate("u_alice");

            mvc.perform(get("/api/users").header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("admin"))
                    .andExpect(jsonPath("$.total").value(1))
                    .andExpect(jsonPath("$.hasMore").value(false));
        }

        @Test
        @DisplayName("status=DEACTIVATED chỉ trả tài khoản đã khoá")
        void listUsers_statusDeactivated_returnsLockedOnly() throws Exception {
            deactivate("u_alice");

            mvc.perform(get("/api/users").param("status", "DEACTIVATED")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("alice"))
                    .andExpect(jsonPath("$.items[0].active").value(false));
        }

        @Test
        @DisplayName("status=ALL trả cả hai nhóm, sắp theo username tăng dần")
        void listUsers_statusAll_returnsBothSortedByUsername() throws Exception {
            deactivate("u_alice");

            mvc.perform(get("/api/users").param("status", "ALL")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].username").value("admin"))
                    .andExpect(jsonPath("$.items[1].username").value("alice"));
        }

        @Test
        @DisplayName("limit + offset cắt đúng trang và tính hasMore theo tổng số")
        void listUsers_pagination_slicesAndFlagsHasMore() throws Exception {
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);

            // trang đầu: 2/3 bản ghi → còn trang sau
            mvc.perform(get("/api/users").param("limit", "2").param("offset", "0")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.total").value(3))
                    .andExpect(jsonPath("$.hasMore").value(true));

            // trang hai: bản ghi cuối → hết
            mvc.perform(get("/api/users").param("limit", "2").param("offset", "2")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("bob"))
                    .andExpect(jsonPath("$.hasMore").value(false));
        }

        @Test
        @DisplayName("query khớp tên hiển thị không dấu (V61 search_normalize)")
        void listUsers_queryWithoutAccents_matchesDisplayName() throws Exception {
            saveUser("u_duc", "duc", "secret123", "Nguyễn Văn Đức", UserRole.USER);

            mvc.perform(get("/api/users").param("query", "van duc")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].username").value("duc"));
        }

        @Test
        @DisplayName("query khớp cả phòng ban, chức danh và email công việc")
        void listUsers_queryMatchesProfileFields() throws Exception {
            var bob = saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            bob.setDepartment("Kế toán");
            bob.setJobTitle("Trưởng phòng");
            bob.setWorkEmail("bob@corp.example");
            userJpa.save(bob);

            mvc.perform(get("/api/users").param("query", "ke toan")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(jsonPath("$.items.length()").value(1));
            mvc.perform(get("/api/users").param("query", "truong phong")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(jsonPath("$.items.length()").value(1));
            mvc.perform(get("/api/users").param("query", "bob@corp")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(jsonPath("$.items.length()").value(1));
        }

        @Test
        @DisplayName("Ký tự wildcard trong query được khớp literal, không nở thành '%'")
        void listUsers_queryWithWildcard_isEscaped() throws Exception {
            mvc.perform(get("/api/users").param("query", "%")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("limit vượt trần bị kẹp về 100")
        void listUsers_limitAboveCap_isClamped() throws Exception {
            mvc.perform(get("/api/users").param("limit", "5000")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.limit").value(100));
        }
    }

    @Nested
    @DisplayName("POST /api/users — tạo tài khoản")
    class CreateUser {

        @Test
        @DisplayName("Tài khoản thường → 403 FORBIDDEN và không tạo user")
        void createUser_normalUser_returns403() throws Exception {
            var body = Map.of("username", "bob", "password", "secret123", "displayName", "Bob");

            mvc.perform(post("/api/users")
                    .header("Authorization", "Bearer " + normalUserToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));

            assertThat(userJpa.findByUsernameIgnoreCase("bob")).isEmpty();
        }

        @Test
        @DisplayName("Admin tạo thành công → 200 + tài khoản mới có role USER, đang hoạt động")
        void createUser_admin_createsActiveUserWithRoleUser() throws Exception {
            var body = Map.of("username", "bob", "password", "secret123", "displayName", "Bob");

            mvc.perform(post("/api/users")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.username").value("bob"))
                    .andExpect(jsonPath("$.displayName").value("Bob"))
                    .andExpect(jsonPath("$.role").value("USER"))
                    .andExpect(jsonPath("$.active").value(true));

            var created = userJpa.findByUsernameIgnoreCase("bob").orElseThrow();
            assertThat(created.getDisplayName()).isEqualTo("Bob");
            assertThat(hasher.matches("secret123", created.getPasswordHash())).isTrue();
        }

        @Test
        @DisplayName("Username trùng → 409 CONFLICT")
        void createUser_duplicateUsername_returns409() throws Exception {
            var body = Map.of("username", "alice", "password", "secret123", "displayName", "Alice Duplicate");

            mvc.perform(post("/api/users")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("CONFLICT"));
        }
    }

    @Nested
    @DisplayName("PUT /api/users/{userId} — cập nhật hồ sơ")
    class UpdateUser {

        @Test
        @DisplayName("Không có token → 401 Unauthorized")
        void updateUser_unauthenticated_returns401() throws Exception {
            mvc.perform(put("/api/users/u_alice")
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("displayName", "Alice Updated"))))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Tài khoản thường → 403 Forbidden")
        void updateUser_normalUser_returns403() throws Exception {
            mvc.perform(put("/api/users/u_alice")
                    .header("Authorization", "Bearer " + normalUserToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("displayName", "Alice Updated"))))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Admin cập nhật hồ sơ + đổi mật khẩu → 200 và mật khẩu mới có hiệu lực")
        void updateUser_admin_updatesProfileAndPassword() throws Exception {
            var body = Map.of(
                    "displayName", "Alice Updated",
                    "department", "HR",
                    "jobTitle", "Recruiter",
                    "workEmail", "alice@example.com",
                    "password", "newsecret123"
            );

            mvc.perform(put("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.displayName").value("Alice Updated"))
                    .andExpect(jsonPath("$.department").value("HR"))
                    .andExpect(jsonPath("$.jobTitle").value("Recruiter"))
                    .andExpect(jsonPath("$.workEmail").value("alice@example.com"));

            var updated = userJpa.findById("u_alice").orElseThrow();
            assertThat(updated.getDisplayName()).isEqualTo("Alice Updated");
            assertThat(hasher.matches("newsecret123", updated.getPasswordHash())).isTrue();
        }
    }

    @Nested
    @DisplayName("PUT /api/users/{userId}/role — phân quyền")
    class UpdateRole {

        @Test
        @DisplayName("Tài khoản thường → 403 Forbidden")
        void updateRole_normalUser_returns403() throws Exception {
            mvc.perform(put("/api/users/u_alice/role")
                    .header("Authorization", "Bearer " + normalUserToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("role", "ADMIN"))))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Admin cấp quyền cho user thường → 200 và user đó gọi được endpoint quản trị")
        void updateRole_grantAdmin_targetGainsAccess() throws Exception {
            mvc.perform(put("/api/users/u_alice/role")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("role", "ADMIN"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.role").value("ADMIN"));

            // Token cũ của Alice vẫn dùng được — quyền đọc từ DB nên có hiệu lực ngay,
            // không phải đợi phát lại token.
            mvc.perform(get("/api/users").header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Thu quyền một admin khác → 200 và người đó mất quyền ngay lập tức")
        void updateRole_revokeAdmin_targetLosesAccessImmediately() throws Exception {
            var second = saveUser("u_second", "second", "secret123", "Admin 2", UserRole.ADMIN);
            var secondToken = jwtService.issue(second.getId(), second.getUsername());

            mvc.perform(put("/api/users/u_second/role")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("role", "USER"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.role").value("USER"));

            mvc.perform(get("/api/users").header("Authorization", "Bearer " + secondToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Admin tự thu quyền của chính mình → 400 FORBIDDEN_SELF_ACTION")
        void updateRole_selfRevoke_returns400() throws Exception {
            saveUser("u_second", "second", "secret123", "Admin 2", UserRole.ADMIN);

            mvc.perform(put("/api/users/u_admin/role")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("role", "USER"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN_SELF_ACTION"));
        }

        @Test
        @DisplayName("Bất biến: admin cuối cùng không thể tự thu quyền, hệ thống luôn còn người quản trị")
        void updateRole_lastAdminCannotRevokeThemselves_systemKeepsAnAdmin() throws Exception {
            // given — u_admin là admin đang hoạt động duy nhất
            assertThat(userJpa.countByRoleAndDeactivatedAtIsNull(UserRole.ADMIN)).isEqualTo(1);

            // when — chính họ là người duy nhất gọi được endpoint này, và lối tự thu quyền bị chặn
            mvc.perform(put("/api/users/u_admin/role")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("role", "USER"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN_SELF_ACTION"));

            // then — vẫn còn đúng một admin hoạt động
            assertThat(userJpa.countByRoleAndDeactivatedAtIsNull(UserRole.ADMIN)).isEqualTo(1);
        }

        @Test
        @DisplayName("Cấp quyền cho tài khoản đang bị khoá → 400 USER_DEACTIVATED")
        void updateRole_grantToDeactivated_returns400() throws Exception {
            deactivate("u_alice");

            mvc.perform(put("/api/users/u_alice/role")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("role", "ADMIN"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("USER_DEACTIVATED"));
        }
    }

    @Nested
    @DisplayName("DELETE /api/users/{userId} — khoá tài khoản")
    class DeactivateUser {

        @Test
        @DisplayName("Không có token → 401 Unauthorized")
        void deactivate_unauthenticated_returns401() throws Exception {
            mvc.perform(delete("/api/users/u_alice"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Tài khoản thường → 403 Forbidden")
        void deactivate_normalUser_returns403() throws Exception {
            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Admin tự khoá chính mình → 400 FORBIDDEN_SELF_ACTION")
        void deactivate_self_returns400() throws Exception {
            mvc.perform(delete("/api/users/u_admin")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN_SELF_ACTION"));
        }

        @Test
        @DisplayName("Admin khoá được một admin khác, miễn không phải chính mình")
        void deactivate_otherAdmin_succeeds() throws Exception {
            var second = saveUser("u_second", "second", "secret123", "Admin 2", UserRole.ADMIN);

            mvc.perform(delete("/api/users/u_second")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(userJpa.findById(second.getId()).orElseThrow().isActive()).isFalse();
            assertThat(userJpa.countByRoleAndDeactivatedAtIsNull(UserRole.ADMIN))
                    .as("người thao tác vẫn là admin đang hoạt động").isEqualTo(1);
        }

        @Test
        @DisplayName("Admin khoá user thường → 200, giữ nguyên tên và mật khẩu, xoá refresh token")
        void deactivate_admin_keepsProfileAndPassword() throws Exception {
            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            var deactivated = userJpa.findById("u_alice").orElseThrow();
            assertThat(deactivated.isActive()).as("cờ khoá được bật").isFalse();
            assertThat(deactivated.getDisplayName())
                    .as("tên hiển thị không bị bôi bẩn bằng tiền tố nữa").isEqualTo("Alice");
            assertThat(hasher.matches("secret123", deactivated.getPasswordHash()))
                    .as("mật khẩu giữ nguyên để mở khoá là thao tác đảo ngược được").isTrue();
        }

        @Test
        @DisplayName("Khoá lại tài khoản đã khoá → 200, không đổi thời điểm khoá (idempotent)")
        void deactivate_alreadyDeactivated_isIdempotent() throws Exception {
            deactivate("u_alice");
            var firstLockedAt = userJpa.findById("u_alice").orElseThrow().getDeactivatedAt();

            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(userJpa.findById("u_alice").orElseThrow().getDeactivatedAt())
                    .isEqualTo(firstLockedAt);
        }

        @Test
        @DisplayName("DB-02: Khoá user KHÔNG xoá tin nhắn của họ (giữ toàn vẹn lịch sử)")
        void deactivate_keepsMessagesAndUserRow() throws Exception {
            seedMessageFrom("u_alice");

            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(userJpa.findById("u_alice")).as("user chỉ bị khoá, không xoá cứng").isPresent();
            assertThat(messageRepo.count()).as("tin nhắn của Alice được giữ nguyên").isEqualTo(1);
        }

        @Test
        @DisplayName("DB-02: Hard-delete user còn tin nhắn bị chặn ở tầng DB (FK messages.sender_id NO ACTION)")
        void hardDeleteUserWithMessages_isBlockedByFk() {
            seedMessageFrom("u_alice");

            assertThatThrownBy(() -> jdbc.update("DELETE FROM users WHERE id = ?", "u_alice"))
                    .isInstanceOf(org.springframework.dao.DataIntegrityViolationException.class);
            assertThat(userJpa.findById("u_alice")).isPresent();
        }
    }

    @Nested
    @DisplayName("POST /api/users/{userId}/reactivate — mở khoá tài khoản")
    class ReactivateUser {

        @Test
        @DisplayName("Tài khoản thường → 403 Forbidden")
        void reactivate_normalUser_returns403() throws Exception {
            deactivate("u_alice");

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Mở khoá không kèm mật khẩu → 200 và đăng nhập lại được bằng mật khẩu cũ")
        void reactivate_withoutPassword_restoresLoginWithOldPassword() throws Exception {
            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.active").value(true));

            login("alice", "secret123").andExpect(status().isOk());
        }

        @Test
        @DisplayName("Mở khoá kèm mật khẩu mới → mật khẩu mới có hiệu lực")
        void reactivate_withNewPassword_setsIt() throws Exception {
            deactivate("u_alice");

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("password", "brandnew123"))))
                    .andExpect(status().isOk());

            login("alice", "brandnew123").andExpect(status().isOk());
        }

        @Test
        @DisplayName("Mật khẩu mới ngắn hơn 8 ký tự → 400 VALIDATION_FAILED")
        void reactivate_shortPassword_returns400() throws Exception {
            deactivate("u_alice");

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("password", "short"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Mở khoá tài khoản đang hoạt động → 200 (idempotent)")
        void reactivate_activeUser_isIdempotent() throws Exception {
            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.active").value(true));
        }
    }

    @Nested
    @DisplayName("Đăng nhập với tài khoản bị khoá")
    class LoginWhenDeactivated {

        @Test
        @DisplayName("Mật khẩu đúng nhưng tài khoản đã khoá → 403 ACCOUNT_DEACTIVATED")
        void login_deactivatedAccount_returns403() throws Exception {
            deactivate("u_alice");

            login("alice", "secret123")
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACCOUNT_DEACTIVATED"));
        }

        @Test
        @DisplayName("Mật khẩu sai trên tài khoản đã khoá → vẫn 401, không lộ trạng thái tài khoản")
        void login_deactivatedAccountWrongPassword_returns401() throws Exception {
            deactivate("u_alice");

            login("alice", "wrong-password")
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Khoá tài khoản đẩy người dùng ra khỏi mọi thiết bị")
    class DeactivationEndsEverySession {

        @Test
        @DisplayName("Access token phát trước lúc khoá không dùng được nữa → 403 ACCOUNT_DEACTIVATED")
        void deactivate_previouslyIssuedAccessToken_isRejected() throws Exception {
            // given — thiết bị của Alice đang cầm access token còn hạn
            mvc.perform(get("/api/me").header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isOk());

            // when — admin khoá tài khoản
            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            // then — chính token đó lập tức bị từ chối, không phải đợi hết TTL
            mvc.perform(get("/api/me").header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACCOUNT_DEACTIVATED"));
        }

        @Test
        @DisplayName("Refresh token đã bị xoá → không gia hạn phiên được")
        void deactivate_refreshToken_isRevoked() throws Exception {
            // given — Alice đăng nhập thật để có refresh token
            var loginBody = login("alice", "secret123").andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString();
            String refreshToken = json.readTree(loginBody).get("refreshToken").asText();

            deactivateViaApi("u_alice");

            mvc.perform(post("/api/auth/refresh")
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("refreshToken", refreshToken))))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Kết nối realtime của người bị khoá bị ngắt ngay")
        void deactivate_realtimeConnections_areDisconnected() throws Exception {
            deactivateViaApi("u_alice");

            verify(centrifugoClient).disconnect("u_alice");
        }

        @Test
        @DisplayName("Khoá lại tài khoản đã khoá không ngắt kết nối lần nữa (idempotent)")
        void deactivate_alreadyDeactivated_doesNotDisconnectAgain() throws Exception {
            deactivate("u_alice");

            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            verify(centrifugoClient, never()).disconnect(anyString());
        }

        @Test
        @DisplayName("Mở khoá xong token cũ dùng lại được ngay → thao tác đảo ngược hoàn toàn")
        void reactivate_previouslyIssuedAccessToken_worksAgain() throws Exception {
            deactivateViaApi("u_alice");
            mvc.perform(get("/api/me").header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isForbidden());

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/me").header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Đăng xuất vẫn gọi được khi đã bị khoá → máy người dùng dọn sạch phiên")
        void deactivate_logout_stillAllowed() throws Exception {
            deactivateViaApi("u_alice");

            mvc.perform(post("/api/auth/logout")
                    .header("Authorization", "Bearer " + normalUserToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("refreshToken", "khong-ton-tai"))))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Khoá tài khoản báo im lặng cho người có hội thoại chung")
    class NotifiesRelatedPeople {

        private static final String ROOM_ID = "c_shared_room";

        @BeforeEach
        void seedSharedRoom() {
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            conversationRepo.save(new ConversationEntity(
                    ROOM_ID, ConversationEntity.TYPE_ROOM, null, "Nhóm chung", "u_bob", Instant.now()));
            memberRepo.saveAndFlush(new ConversationMemberEntity(
                    ROOM_ID, "u_bob", ConversationMemberEntity.ROLE_ADMIN, null));
            memberRepo.saveAndFlush(new ConversationMemberEntity(
                    ROOM_ID, "u_alice", ConversationMemberEntity.ROLE_MEMBER, null));
        }

        @Test
        @DisplayName("Người cùng nhóm nhận user.account_status với active=false trên kênh riêng")
        void deactivate_publishesStatusEventToPeers() throws Exception {
            deactivateViaApi("u_alice");

            assertThat(lastAccountStatusEventOn("system:u_bob"))
                    .as("payload báo đúng ai vừa bị khoá")
                    .containsEntry("userId", "u_alice")
                    .containsEntry("active", false);
        }

        @Test
        @DisplayName("Không bắn ngược về chính người bị khoá — kết nối của họ vừa bị ngắt")
        void deactivate_doesNotPublishToTheLockedUser() throws Exception {
            deactivateViaApi("u_alice");

            verify(centrifugoClient, never()).publish(eq("system:u_alice"), any());
        }

        @Test
        @DisplayName("Mở khoá phát lại sự kiện với active=true để giao diện tự hồi")
        void reactivate_publishesStatusEventWithActiveTrue() throws Exception {
            deactivateViaApi("u_alice");

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(lastAccountStatusEventOn("system:u_bob"))
                    .containsEntry("userId", "u_alice")
                    .containsEntry("active", true);
        }

        @Test
        @DisplayName("Danh sách thành viên nhóm đánh dấu người bị khoá là active=false")
        void roomMembers_markDeactivatedMember() throws Exception {
            deactivateViaApi("u_alice");
            String bobToken = jwtService.issue("u_bob", "bob");

            mvc.perform(get("/api/rooms/" + ROOM_ID + "/members")
                    .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[?(@.userId=='u_alice')].active").value(false))
                    .andExpect(jsonPath("$[?(@.userId=='u_bob')].active").value(true));
        }

        /** Payload {@code user.account_status} gần nhất đẩy lên một kênh, hoặc lỗi nếu chưa có. */
        @SuppressWarnings("unchecked")
        private Map<String, Object> lastAccountStatusEventOn(String channel) {
            var payloads = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, atLeastOnce()).publish(eq(channel), payloads.capture());
            return payloads.getAllValues().stream()
                    .map(payload -> (Map<String, Object>) payload)
                    .filter(payload -> "user.account_status".equals(payload.get("type")))
                    .reduce((first, second) -> second)
                    .orElseThrow(() -> new AssertionError(
                            "Không có sự kiện user.account_status nào trên kênh " + channel));
        }
    }

    @Nested
    @DisplayName("Khoá trưởng nhóm thì nhóm được chuyển quyền, không bị bỏ rơi")
    class RoomOwnershipHandover {

        @Test
        @DisplayName("Có phó nhóm → phó nhóm vào sớm nhất lên làm trưởng")
        void deactivateOwner_promotesOldestDeputy() throws Exception {
            // given — Alice là trưởng; Bob (phó, vào sau) và Carol (phó, vào sớm nhất)
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            saveUser("u_carol", "carol", "secret123", "Carol", UserRole.USER);
            seedRoom("c_room1", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_bob", ConversationMemberEntity.ROLE_ADMIN,
                    "u_carol", ConversationMemberEntity.ROLE_ADMIN),
                    Map.of("u_alice", 0, "u_bob", 20, "u_carol", 10));

            deactivateViaApi("u_alice");

            assertThat(conversationRepo.findById("c_room1").orElseThrow().getOwnerId())
                    .as("phó nhóm vào sớm nhất lên làm trưởng").isEqualTo("u_carol");
        }

        @Test
        @DisplayName("Không có phó nhóm → thành viên vào sớm nhất lên làm trưởng, kèm quyền phó")
        void deactivateOwner_promotesOldestMember() throws Exception {
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            saveUser("u_carol", "carol", "secret123", "Carol", UserRole.USER);
            seedRoom("c_room2", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_bob", ConversationMemberEntity.ROLE_MEMBER,
                    "u_carol", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_bob", 10, "u_carol", 20));

            deactivateViaApi("u_alice");

            assertThat(conversationRepo.findById("c_room2").orElseThrow().getOwnerId())
                    .isEqualTo("u_bob");
            assertThat(memberRole("c_room2", "u_bob"))
                    .as("trưởng nhóm mới phải có quyền phó nhóm kèm theo")
                    .isEqualTo(ConversationMemberEntity.ROLE_ADMIN);
        }

        @Test
        @DisplayName("Trưởng nhóm bị khoá mất sạch quyền quản trị, ở lại làm thành viên thường")
        void deactivatedOwner_losesAllPrivileges() throws Exception {
            // given — Alice là trưởng nhóm (created_by) và đang giữ quyền phó nhóm
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            seedRoom("c_room3", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_bob", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_bob", 10));

            deactivateViaApi("u_alice");

            // then — quyền quản trị bị tước, nhưng vẫn là thành viên nhóm
            assertThat(memberRole("c_room3", "u_alice"))
                    .as("tài khoản bị khoá không được giữ quyền quản trị nào")
                    .isEqualTo(ConversationMemberEntity.ROLE_MEMBER);
        }

        @Test
        @DisplayName("Mở khoá KHÔNG trả lại quyền quản trị — phải được trưởng nhóm mới trao")
        void reactivate_doesNotRestorePrivileges() throws Exception {
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            seedRoom("c_room7", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_bob", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_bob", 10));
            deactivateViaApi("u_alice");

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(memberRole("c_room7", "u_alice"))
                    .as("quyền quản trị không được tự sống lại khi mở khoá")
                    .isEqualTo(ConversationMemberEntity.ROLE_MEMBER);
        }

        @Test
        @DisplayName("Ứng viên đang bị khoá không được chọn kế nhiệm dù vào sớm hơn")
        void deactivateOwner_skipsDeactivatedCandidates() throws Exception {
            // given — Bình là phó nhóm vào sớm nhất nhưng tài khoản đang bị khoá;
            // Chi chỉ là thành viên thường và vào sau.
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            seedRoom("c_skip", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_ADMIN,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));
            deactivate("u_binh");

            deactivateViaApi("u_alice");

            // then — trao cho người còn dùng được app, nếu không nhóm kẹt y như cũ
            assertThat(conversationRepo.findById("c_skip").orElseThrow().getOwnerId())
                    .as("tài khoản đang bị khoá không thể làm trưởng nhóm")
                    .isEqualTo("u_chi");
        }

        @Test
        @DisplayName("Gợi ý mặc định trong owned-rooms cũng bỏ qua người đang bị khoá")
        void listOwnedRooms_defaultSuccessorSkipsDeactivated() throws Exception {
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            seedRoom("c_skip2", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_ADMIN,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));
            deactivate("u_binh");

            mvc.perform(get("/api/users/u_alice/owned-rooms")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].defaultSuccessorId").value("u_chi"))
                    .andExpect(jsonPath("$[0].candidates[0].userId").value("u_chi"))
                    .andExpect(jsonPath("$[0].candidates[1].active").value(false));
        }

        @Test
        @DisplayName("Nhóm chỉ còn mình trưởng nhóm → giữ nguyên, không có ai để chuyển")
        void deactivateOwner_soleMember_keepsOwnership() throws Exception {
            seedRoom("c_room4", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN),
                    Map.of("u_alice", 0));

            deactivateViaApi("u_alice");

            assertThat(conversationRepo.findById("c_room4").orElseThrow().getOwnerId())
                    .isEqualTo("u_alice");
        }

        @Test
        @DisplayName("Mở khoá KHÔNG đòi lại quyền trưởng nhóm — nhóm đã có trưởng mới")
        void reactivate_doesNotTakeOwnershipBack() throws Exception {
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            seedRoom("c_room5", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_bob", ConversationMemberEntity.ROLE_ADMIN),
                    Map.of("u_alice", 0, "u_bob", 10));
            deactivateViaApi("u_alice");

            mvc.perform(post("/api/users/u_alice/reactivate")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk());

            assertThat(conversationRepo.findById("c_room5").orElseThrow().getOwnerId())
                    .isEqualTo("u_bob");
        }

        @Test
        @DisplayName("Chỉ đụng nhóm người đó làm trưởng — nhóm của người khác giữ nguyên")
        void deactivateOwner_leavesOtherRoomsAlone() throws Exception {
            saveUser("u_bob", "bob", "secret123", "Bob", UserRole.USER);
            seedRoom("c_room6", "u_bob", Map.of(
                    "u_bob", ConversationMemberEntity.ROLE_ADMIN,
                    "u_alice", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_bob", 0, "u_alice", 10));

            deactivateViaApi("u_alice");

            assertThat(conversationRepo.findById("c_room6").orElseThrow().getOwnerId())
                    .isEqualTo("u_bob");
            assertThat(memberRole("c_room6", "u_alice"))
                    .as("người bị khoá không được thăng chức ở nhóm họ chỉ là thành viên")
                    .isEqualTo(ConversationMemberEntity.ROLE_MEMBER);
        }

        /**
         * @param joinOffsetsSeconds thứ tự vào nhóm — quyết định ai được chọn kế nhiệm.
         *        Phải ghi bằng SQL: {@code joined_at} là cột {@code insertable = false},
         *        DB tự điền {@code now()} nên mọi thành viên chèn cùng transaction sẽ
         *        trùng thời điểm và thứ tự trở nên ngẫu nhiên.
         */
        private void seedRoom(String roomId, String ownerId,
                              Map<String, String> rolesByUserId,
                              Map<String, Integer> joinOffsetsSeconds) {
            conversationRepo.save(new ConversationEntity(
                    roomId, ConversationEntity.TYPE_ROOM, null, "Nhóm thử", ownerId, Instant.now()));
            var base = Instant.now().minusSeconds(3600);
            rolesByUserId.forEach((userId, role) -> {
                memberRepo.saveAndFlush(new ConversationMemberEntity(roomId, userId, role, null));
                jdbc.update("UPDATE conversation_members SET joined_at = ? "
                                + "WHERE conversation_id = ? AND user_id = ?",
                        java.sql.Timestamp.from(base.plusSeconds(joinOffsetsSeconds.get(userId))),
                        roomId, userId);
            });
        }

        @Test
        @DisplayName("Admin chỉ định người kế nhiệm → chọn đúng người đó, không theo luật tự động")
        void deactivateOwner_withExplicitSuccessor_honoursAdminChoice() throws Exception {
            // given — Bình là phó nhóm vào sớm nhất (luật tự động sẽ chọn Bình),
            // nhưng admin muốn trao cho Chi.
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            seedRoom("c_choice", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_ADMIN,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));

            // when
            deactivateWithSuccessors(Map.of("c_choice", "u_chi"));

            // then
            assertThat(conversationRepo.findById("c_choice").orElseThrow().getOwnerId())
                    .as("người admin chỉ định thắng luật tự động").isEqualTo("u_chi");
            assertThat(memberRole("c_choice", "u_chi"))
                    .as("người được chọn phải có quyền để dùng được").isEqualTo(ConversationMemberEntity.ROLE_ADMIN);
        }

        @Test
        @DisplayName("Nhóm không được chỉ định trong cùng lần khoá → vẫn theo luật tự động")
        void deactivateOwner_mixedChoices_fallsBackPerRoom() throws Exception {
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            seedRoom("c_chosen", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_MEMBER,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));
            seedRoom("c_auto", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_MEMBER,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));

            deactivateWithSuccessors(Map.of("c_chosen", "u_chi"));

            assertThat(conversationRepo.findById("c_chosen").orElseThrow().getOwnerId())
                    .isEqualTo("u_chi");
            assertThat(conversationRepo.findById("c_auto").orElseThrow().getOwnerId())
                    .as("nhóm không chỉ định vẫn lấy người vào sớm nhất").isEqualTo("u_binh");
        }

        @Test
        @DisplayName("Chỉ định người ngoài nhóm → 400 và KHÔNG khoá tài khoản")
        void deactivateOwner_successorNotInRoom_returns400AndKeepsAccountActive() throws Exception {
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_ngoai", "ngoai", "secret123", "Người ngoài", UserRole.USER);
            seedRoom("c_guard", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10));

            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(
                            Map.of("successorByRoomId", Map.of("c_guard", "u_ngoai")))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_SUCCESSOR"));

            assertThat(userJpa.findById("u_alice").orElseThrow().isActive())
                    .as("chỉ định sai phải chặn trước khi đụng vào dữ liệu").isTrue();
            assertThat(conversationRepo.findById("c_guard").orElseThrow().getOwnerId())
                    .isEqualTo("u_alice");
        }

        @Test
        @DisplayName("GET owned-rooms liệt kê nhóm kèm ứng viên và gợi ý mặc định")
        void listOwnedRooms_returnsCandidatesWithDefault() throws Exception {
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            seedRoom("c_preview", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_MEMBER,
                    "u_chi", ConversationMemberEntity.ROLE_ADMIN),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));

            mvc.perform(get("/api/users/u_alice/owned-rooms")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].roomId").value("c_preview"))
                    .andExpect(jsonPath("$[0].memberCount").value(3))
                    .andExpect(jsonPath("$[0].defaultSuccessorId")
                            .value("u_chi"))  // phó nhóm đứng trước thành viên thường
                    .andExpect(jsonPath("$[0].candidates.length()").value(2));
        }

        @Test
        @DisplayName("Chỉ định người đang bị khoá → 400 và KHÔNG khoá tài khoản")
        void deactivateOwner_successorIsDeactivated_returns400AndKeepsAccountActive() throws Exception {
            // given — Bình còn hoạt động, Chi đã bị khoá; admin lại chỉ định Chi
            saveUser("u_binh", "binh", "secret123", "Bình", UserRole.USER);
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            deactivate("u_chi");
            seedRoom("c_locked_pick", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_binh", ConversationMemberEntity.ROLE_MEMBER,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_binh", 10, "u_chi", 20));

            // when / then — trao nhóm cho một tài khoản bị khoá là để nhóm kẹt tiếp
            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(
                            Map.of("successorByRoomId", Map.of("c_locked_pick", "u_chi")))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_SUCCESSOR"));

            assertThat(userJpa.findById("u_alice").orElseThrow().isActive())
                    .as("chỉ định sai phải chặn trước khi đụng vào dữ liệu").isTrue();
            assertThat(conversationRepo.findById("c_locked_pick").orElseThrow().getOwnerId())
                    .isEqualTo("u_alice");
        }

        @Test
        @DisplayName("Mọi ứng viên đều bị khoá → owned-rooms không gợi ý ai, khoá vẫn đi tiếp")
        void listOwnedRooms_allCandidatesDeactivated_returnsNullDefault() throws Exception {
            // given — nhóm chỉ còn Chi, mà Chi cũng đã bị khoá
            saveUser("u_chi", "chi", "secret123", "Chi", UserRole.USER);
            deactivate("u_chi");
            seedRoom("c_all_locked", "u_alice", Map.of(
                    "u_alice", ConversationMemberEntity.ROLE_ADMIN,
                    "u_chi", ConversationMemberEntity.ROLE_MEMBER),
                    Map.of("u_alice", 0, "u_chi", 10));

            // when / then — không gợi ý để hộp thoại đừng điền sẵn một lựa chọn bị từ chối
            mvc.perform(get("/api/users/u_alice/owned-rooms")
                    .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].defaultSuccessorId").doesNotExist())
                    .andExpect(jsonPath("$[0].candidates.length()")
                            .value(1)); // vẫn liệt kê để admin hiểu vì sao thiếu người

            // Không chỉ định ai thì luật tự động vẫn trao cho Chi — lựa chọn tốt nhất còn lại
            deactivateViaApi("u_alice");
            assertThat(conversationRepo.findById("c_all_locked").orElseThrow().getOwnerId())
                    .as("thà có trưởng nhóm bị khoá còn hơn nhóm không có trưởng")
                    .isEqualTo("u_chi");
        }

        @Test
        @DisplayName("Tài khoản thường gọi owned-rooms → 403, không lộ thành viên nhóm người khác")
        void listOwnedRooms_normalUser_returns403() throws Exception {
            mvc.perform(get("/api/users/u_alice/owned-rooms")
                    .header("Authorization", "Bearer " + normalUserToken))
                    .andExpect(status().isForbidden());
        }

        /** Khoá u_alice kèm bảng chỉ định người kế nhiệm. */
        private void deactivateWithSuccessors(Map<String, String> successorByRoomId) throws Exception {
            mvc.perform(delete("/api/users/u_alice")
                    .header("Authorization", "Bearer " + adminToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(
                            Map.of("successorByRoomId", successorByRoomId))))
                    .andExpect(status().isOk());
        }

        private String memberRole(String roomId, String userId) {
            return memberRepo.findById(new ConversationMemberEntity.Key(roomId, userId))
                    .orElseThrow().getRole();
        }
    }

    // ----- helpers -----

    private UserEntity saveUser(String id, String username, String rawPassword, String displayName, UserRole role) {
        var entity = new UserEntity(id, username, hasher.hash(rawPassword), displayName, Instant.now());
        entity.setRole(role);
        return userJpa.save(entity);
    }

    /** Khoá qua đúng endpoint admin — dùng khi test quan tâm tới tác dụng phụ của thao tác. */
    private void deactivateViaApi(String userId) throws Exception {
        mvc.perform(delete("/api/users/" + userId)
                .header("Authorization", "Bearer " + adminToken))
                .andExpect(status().isOk());
    }

    /** Bật cờ khoá thẳng trong DB — dùng khi test chỉ cần "trạng thái đã khoá" làm tiền đề. */
    private void deactivate(String userId) {
        var entity = userJpa.findById(userId).orElseThrow();
        entity.setDeactivatedAt(Instant.now());
        userJpa.save(entity);
    }

    private org.springframework.test.web.servlet.ResultActions login(String username, String password) throws Exception {
        return mvc.perform(post("/api/auth/login")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("username", username, "password", password))));
    }

    /** Tạo một hội thoại tối thiểu + một tin nhắn do {@code senderId} gửi. */
    private void seedMessageFrom(String senderId) {
        var conv = new ConversationEntity(
                "c_db02_" + senderId, "dm", senderId + "_peer", null, senderId, Instant.now());
        conversationRepo.save(conv);
        messageRepo.jdbcSave(new MessageEntity(
                "m_db02_" + senderId, conv.getId(), senderId, null, "text", "hello", Instant.now()));
    }
}
