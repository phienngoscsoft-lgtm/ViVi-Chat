package com.example.chat.auth.ldap;

import com.example.chat.auth.PasswordHasher;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.AuthSource;
import com.example.chat.user.User;
import com.example.chat.user.UserJpaRepository;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UserRole;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

import java.time.Instant;
import java.util.Map;

import static com.example.chat.auth.ldap.LdapTestDirectory.ALICE_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.ALLOWED_GROUP_DN;
import static com.example.chat.auth.ldap.LdapTestDirectory.BOB_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.DIRECTORY_ADMIN_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.NONAME_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.SERVICE_DN;
import static com.example.chat.auth.ldap.LdapTestDirectory.SERVICE_PASSWORD;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.http.MediaType.APPLICATION_JSON;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 041 — đăng nhập LDAP qua API thật, với danh bạ giả lập trong bộ nhớ
 * ({@link LdapTestDirectory}) và nhóm được phép {@code cn=chat-users}.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Đăng nhập bằng LDAP / Active Directory (LdapLoginIT)")
class LdapLoginIT {

    /** Khởi động trong static để địa chỉ có sẵn trước khi Spring đọc cấu hình. */
    private static final LdapTestDirectory DIRECTORY = startedDirectory();

    private static final String LOCAL_ADMIN_PASSWORD = "local-admin-pass";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserRepository userRepository;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PasswordHasher hasher;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;

    private static LdapTestDirectory startedDirectory() {
        var directory = new LdapTestDirectory();
        directory.start();
        return directory;
    }

    @DynamicPropertySource
    static void ldapProperties(DynamicPropertyRegistry registry) {
        registry.add("app.auth.ldap.enabled", () -> "true");
        registry.add("app.auth.ldap.url", DIRECTORY::url);
        registry.add("app.auth.ldap.bind-dn", () -> SERVICE_DN);
        registry.add("app.auth.ldap.bind-password", () -> SERVICE_PASSWORD);
        registry.add("app.auth.ldap.user-search-base", () -> LdapTestDirectory.PEOPLE_BASE);
        registry.add("app.auth.ldap.user-search-filter", () -> "(uid={0})");
        registry.add("app.auth.ldap.allowed-group-dn", () -> ALLOWED_GROUP_DN);
        registry.add("app.auth.ldap.connect-timeout", () -> "2s");
        registry.add("app.auth.ldap.read-timeout", () -> "2s");
    }

    @AfterAll
    static void stopDirectory() {
        DIRECTORY.stop();
    }

    @BeforeEach
    void clean() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
    }

    private ResultActions login(String username, String password) throws Exception {
        return mvc.perform(post("/api/auth/login")
                .contentType(APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("username", username, "password", password))));
    }

    private String tokenOf(ResultActions loginResult) throws Exception {
        JsonNode body = json.readTree(loginResult.andReturn().getResponse().getContentAsString());
        return body.get("token").asText();
    }

    private User createLocalAdmin(String username) {
        User admin = userRepository.save(username, hasher.hash(LOCAL_ADMIN_PASSWORD), "Quản trị");
        return userRepository.updateRole(admin.id(), UserRole.ADMIN);
    }

    @Nested
    @DisplayName("POST /api/auth/login — tài khoản danh bạ")
    class DirectoryLogin {

        @Test
        @DisplayName("Lần đầu đúng mật khẩu domain → 200, tạo tài khoản LDAP với hồ sơ từ danh bạ")
        void login_firstTime_createsLdapUserWithProfile() throws Exception {
            // FR-003, FR-007
            login("alice", ALICE_PASSWORD)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.token").isNotEmpty())
                    .andExpect(jsonPath("$.user.authSource").value("LDAP"))
                    .andExpect(jsonPath("$.user.displayName").value("Alice Nguyễn"))
                    .andExpect(jsonPath("$.user.workEmail").value("alice@congty.local"))
                    .andExpect(jsonPath("$.user.department").value("Phòng Kế toán"))
                    .andExpect(jsonPath("$.user.jobTitle").value("Kế toán trưởng"));

            User created = userRepository.findByUsername("alice").orElseThrow();
            assertThat(created.authSource()).isEqualTo(AuthSource.LDAP);
            assertThat(hasher.matches(ALICE_PASSWORD, created.passwordHash()))
                    .as("mật khẩu domain không được lưu thành mật khẩu nội bộ")
                    .isFalse();
        }

        @Test
        @DisplayName("Lần hai (khác hoa thường) → dùng lại tài khoản cũ, không ghi đè hồ sơ đã sửa")
        void login_again_reusesUserWithoutOverwritingProfile() throws Exception {
            // FR-008
            login("alice", ALICE_PASSWORD).andExpect(status().isOk());
            User first = userRepository.findByUsername("alice").orElseThrow();
            userRepository.updateProfile(first.id(), "Alice (đã sửa trong app)", null, null, null);

            login("ALICE", ALICE_PASSWORD)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.user.id").value(first.id()))
                    .andExpect(jsonPath("$.user.displayName").value("Alice (đã sửa trong app)"));
            assertThat(userJpa.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Danh bạ thiếu tên hiển thị → dùng tên đăng nhập")
        void login_missingDisplayName_fallsBackToUsername() throws Exception {
            login("noname", NONAME_PASSWORD)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.user.displayName").value("noname"));
        }

        @Test
        @DisplayName("Sai mật khẩu và tên không tồn tại → cùng 401, cùng message")
        void login_wrongPasswordAndUnknownUser_indistinguishable() throws Exception {
            // FR-010: chống dò tài khoản
            var wrongPassword = login("alice", "sai-mat-khau")
                    .andExpect(status().isUnauthorized()).andReturn().getResponse().getContentAsString();
            var unknownUser = login("ghost", "sai-mat-khau")
                    .andExpect(status().isUnauthorized()).andReturn().getResponse().getContentAsString();

            JsonNode wrong = json.readTree(wrongPassword);
            JsonNode unknown = json.readTree(unknownUser);
            assertThat(wrong.get("error")).isEqualTo(unknown.get("error"));
            assertThat(wrong.get("message")).isEqualTo(unknown.get("message"));
            assertThat(userJpa.count()).as("đăng nhập hỏng không được tạo tài khoản").isZero();
        }

        @Test
        @DisplayName("Tên '*' → 401, không đăng nhập lan sang người khác")
        void login_wildcardUsername_rejected() throws Exception {
            // FR-004
            login("*", ALICE_PASSWORD).andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Đúng mật khẩu nhưng ngoài nhóm được phép → 403 LDAP_ACCESS_DENIED, không tạo tài khoản")
        void login_notInAllowedGroup_returns403() throws Exception {
            // FR-011
            login("bob", BOB_PASSWORD)
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value(LdapErrorCodes.ACCESS_DENIED));
            assertThat(userRepository.findByUsername("bob")).isEmpty();
        }

        @Test
        @DisplayName("Tài khoản LDAP bị admin khoá → 403 ACCOUNT_DEACTIVATED dù đúng mật khẩu domain")
        void login_deactivatedLdapUser_returns403() throws Exception {
            // FR-013
            login("alice", ALICE_PASSWORD).andExpect(status().isOk());
            User alice = userRepository.findByUsername("alice").orElseThrow();
            userRepository.updateDeactivatedAt(alice.id(), Instant.now());

            login("alice", ALICE_PASSWORD)
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACCOUNT_DEACTIVATED"));
        }

        @Test
        @DisplayName("Máy chủ LDAP sập → 503 LDAP_UNAVAILABLE thay vì 'sai mật khẩu'")
        void login_directoryDown_returns503() throws Exception {
            // FR-012
            DIRECTORY.stop();
            try {
                login("alice", ALICE_PASSWORD)
                        .andExpect(status().isServiceUnavailable())
                        .andExpect(jsonPath("$.error").value(LdapErrorCodes.UNAVAILABLE));
            } finally {
                DIRECTORY.start();
            }
        }
    }

    @Nested
    @DisplayName("POST /api/auth/login — tài khoản nội bộ khi LDAP bật")
    class LocalAccounts {

        @Test
        @DisplayName("Admin nội bộ đăng nhập bằng mật khẩu nội bộ → 200, nguồn LOCAL")
        void login_localAdmin_succeeds() throws Exception {
            createLocalAdmin("quantri");

            login("quantri", LOCAL_ADMIN_PASSWORD)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.user.authSource").value("LOCAL"));
        }

        @Test
        @DisplayName("Máy chủ LDAP sập → admin nội bộ vẫn đăng nhập được")
        void login_localAdminWhileDirectoryDown_succeeds() throws Exception {
            // SC-004
            createLocalAdmin("quantri");
            DIRECTORY.stop();
            try {
                login("quantri", LOCAL_ADMIN_PASSWORD).andExpect(status().isOk());
            } finally {
                DIRECTORY.start();
            }
        }

        @Test
        @DisplayName("Người trong danh bạ trùng tên 'admin' dùng mật khẩu domain → 401, không chiếm được tài khoản nội bộ")
        void login_directoryUserWithSameNameAsLocal_rejected() throws Exception {
            // FR-009
            User localAdmin = createLocalAdmin("admin");

            login("admin", DIRECTORY_ADMIN_PASSWORD).andExpect(status().isUnauthorized());
            assertThat(userRepository.findById(localAdmin.id()).orElseThrow().authSource())
                    .isEqualTo(AuthSource.LOCAL);
        }
    }

    @Nested
    @DisplayName("Mật khẩu tài khoản LDAP do công ty quản lý")
    class PasswordManagedByDirectory {

        @Test
        @DisplayName("PUT /api/auth/change-password với tài khoản LDAP → 400 PASSWORD_MANAGED_BY_LDAP")
        void changePassword_ldapUser_returns400() throws Exception {
            // FR-014
            String token = tokenOf(login("alice", ALICE_PASSWORD).andExpect(status().isOk()));

            mvc.perform(put("/api/auth/change-password")
                            .header("Authorization", "Bearer " + token)
                            .contentType(APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "oldPassword", ALICE_PASSWORD, "newPassword", "matkhaumoi123"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value(LdapErrorCodes.PASSWORD_MANAGED_BY_LDAP));
        }

        @Test
        @DisplayName("Admin đặt lại mật khẩu cho tài khoản LDAP → 400 PASSWORD_MANAGED_BY_LDAP")
        void adminResetPassword_ldapUser_returns400() throws Exception {
            // FR-014
            createLocalAdmin("quantri");
            String adminToken = tokenOf(login("quantri", LOCAL_ADMIN_PASSWORD).andExpect(status().isOk()));
            login("alice", ALICE_PASSWORD).andExpect(status().isOk());
            String aliceId = userRepository.findByUsername("alice").orElseThrow().id();

            mvc.perform(post("/api/users/" + aliceId + "/reset-password")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value(LdapErrorCodes.PASSWORD_MANAGED_BY_LDAP));
        }

        @Test
        @DisplayName("Admin sửa hồ sơ kèm mật khẩu cho tài khoản LDAP → 400, hồ sơ không bị đổi dở dang")
        void adminUpdateUserWithPassword_ldapUser_returns400WithoutPartialUpdate() throws Exception {
            // FR-014
            createLocalAdmin("quantri");
            String adminToken = tokenOf(login("quantri", LOCAL_ADMIN_PASSWORD).andExpect(status().isOk()));
            login("alice", ALICE_PASSWORD).andExpect(status().isOk());
            String aliceId = userRepository.findByUsername("alice").orElseThrow().id();

            mvc.perform(put("/api/users/" + aliceId)
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "displayName", "Tên mới", "password", "matkhaumoi123"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value(LdapErrorCodes.PASSWORD_MANAGED_BY_LDAP));
            assertThat(userRepository.findById(aliceId).orElseThrow().displayName())
                    .isEqualTo("Alice Nguyễn");
        }
    }
}
