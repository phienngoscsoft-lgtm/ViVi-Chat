package com.example.chat.auth;

import com.example.chat.avatar.AvatarProperties;
import com.example.chat.common.ApiException;
import com.example.chat.user.User;
import com.example.chat.user.UserJpaRepository;
import com.example.chat.user.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class AuthServiceTest {

    private FakeUserRepository repo;
    private FakePasswordHasher hasher;
    private FakeJwtService jwt;
    private SessionRevoker sessionRevoker;
    private AuthService service;

    @BeforeEach
    void setUp() {
        repo = new FakeUserRepository();
        hasher = new FakePasswordHasher();
        jwt = new FakeJwtService();
        var avatarProps = new AvatarProperties("avatars",
                "http://localhost:9000/avatars", 5_242_880L,
                new AvatarProperties.Gc(Duration.ofHours(24), "0 0 * * * *"));
        var refreshTokenRepo = org.mockito.Mockito.mock(RefreshTokenRepository.class);
        // Hạn mức license được kiểm riêng ở LicenseSeatGuardTest; ở đây mock không chặn gì.
        var licenseSeatGuard = org.mockito.Mockito.mock(com.example.chat.license.LicenseSeatGuard.class);
        // Hiệu lực thật của việc thu hồi phiên được kiểm ở AccountStatusEnforcementFilterTest
        // và AdminUserManagementIT; ở đây chỉ cần nó không ném.
        sessionRevoker = org.mockito.Mockito.mock(SessionRevoker.class);
        // LDAP tắt: các test ở đây chỉ phủ luồng mật khẩu nội bộ (LDAP có LdapLoginIT riêng).
        var ldapDisabled = new com.example.chat.auth.ldap.LdapProperties(false, null, false, null, null,
                null, null, null, null, null, null, null, null, null, null);
        var ldapLoginService = org.mockito.Mockito.mock(com.example.chat.auth.ldap.LdapLoginService.class);
        service = new AuthService(repo, hasher, jwt, avatarProps, refreshTokenRepo, licenseSeatGuard, sessionRevoker,
                ldapDisabled, ldapLoginService,
                org.mockito.Mockito.mock(com.example.chat.audit.AuditRecorder.class),
                org.mockito.Mockito.mock(com.example.chat.auth.twofactor.TwoFactorService.class),
                org.mockito.Mockito.mock(com.example.chat.auth.twofactor.TwoFactorChallengeTokens.class));
    }

    @Test
    void register_persists_hashed_password_and_returns_token() {
        var resp = service.register(new AuthDtos.RegisterRequest("alice", "secret123", "Alice"));

        assertThat(resp.token()).isEqualTo("token-for-alice");
        assertThat(resp.expiresIn()).isEqualTo(604800);
        assertThat(resp.user().username()).isEqualTo("alice");
        assertThat(repo.savedUsers).hasSize(1);
        assertThat(repo.savedUsers.get(0).passwordHash())
                .startsWith("$2a$10$")
                .doesNotContain("secret123");
        assertThat(hasher.hashCallCount).isEqualTo(1);
    }

    @Test
    void register_fallback_displayName_to_username_when_blank() {
        service.register(new AuthDtos.RegisterRequest("bob", "password1", ""));
        assertThat(repo.savedUsers.get(0).displayName()).isEqualTo("bob");

        repo.reset();
        service.register(new AuthDtos.RegisterRequest("carol", "password1", null));
        assertThat(repo.savedUsers.get(0).displayName()).isEqualTo("carol");
    }

    @Test
    void register_throws_conflict_when_username_exists() {
        repo.byUsername.put("alice", new User("u_x", "alice", fakeHash("other"), "X", Instant.now(), null, null));

        assertThatThrownBy(() -> service.register(new AuthDtos.RegisterRequest("alice", "secret123", "X")))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.CONFLICT);
                });
        assertThat(repo.savedUsers).isEmpty();
    }

    @Test
    void login_succeeds_when_credentials_match() {
        var stored = new User("u_abc", "alice", fakeHash("secret123"), "Alice", Instant.now(), null, null);
        repo.byUsername.put("alice", stored);

        // Không bật 2FA (mock trả false) → có token ngay.
        var resp = (AuthDtos.AuthResponse) service.login(new AuthDtos.LoginRequest("alice", "secret123"));

        assertThat(resp.token()).isEqualTo("token-for-alice");
        assertThat(resp.user().id()).isEqualTo("u_abc");
    }

    @Test
    void login_throws_same_unauthorized_for_unknown_user_and_wrong_password() {
        // case 1: user không tồn tại
        var ex1 = catchApi(() -> service.login(new AuthDtos.LoginRequest("ghost", "any")));

        // case 2: user tồn tại nhưng password sai
        repo.byUsername.put("alice", new User("u_x", "alice", fakeHash("secret123"), "Alice", Instant.now(), null, null));
        var ex2 = catchApi(() -> service.login(new AuthDtos.LoginRequest("alice", "wrong")));

        // SC-006 / FR-008: status + message + code IDENTICAL
        assertThat(ex1.getStatus()).isEqualTo(HttpStatus.UNAUTHORIZED);
        assertThat(ex2.getStatus()).isEqualTo(HttpStatus.UNAUTHORIZED);
        assertThat(ex1.getMessage()).isEqualTo(ex2.getMessage());
        assertThat(ex1.getCode()).isEqualTo(ex2.getCode());
    }

    @Test
    @DisplayName("SEC-19: Đăng nhập với username không tồn tại vẫn tốn một lần so BCrypt (không lộ tài khoản qua thời gian phản hồi)")
    void login_unknownUser_stillSpendsPasswordCheckTime() {
        catchApi(() -> service.login(new AuthDtos.LoginRequest("ghost", "any")));

        assertThat(hasher.spendMatchTimeCallCount).isEqualTo(1);
    }

    @Test
    void changePassword_succeeds_when_oldPassword_matches() {
        var stored = new User("u_abc", "alice", fakeHash("secret123"), "Alice", Instant.now(), null, null);
        repo.savedUsers.add(stored);
        repo.byUsername.put("alice", stored);

        var req = new AuthDtos.ChangePasswordRequest("secret123", "newSecret123");
        var resp = service.changePassword("u_abc", req);

        assertThat(resp.token()).isEqualTo("token-for-alice");
        
        // Xác minh mật khẩu trong repo đã được cập nhật
        var updatedUser = repo.findById("u_abc").orElseThrow();
        assertThat(hasher.matches("newSecret123", updatedUser.passwordHash())).isTrue();
    }

    @Test
    void changePassword_throws_badRequest_when_oldPassword_mismatches() {
        var stored = new User("u_abc", "alice", fakeHash("secret123"), "Alice", Instant.now(), null, null);
        repo.savedUsers.add(stored);
        repo.byUsername.put("alice", stored);

        var req = new AuthDtos.ChangePasswordRequest("wrongPassword", "newSecret123");
        
        assertThatThrownBy(() -> service.changePassword("u_abc", req))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.BAD_REQUEST);
                    assertThat(ex.getCode()).isEqualTo("INVALID_PASSWORD");
                });
    }

    @Test
    void changePassword_throws_notFound_when_user_not_exists() {
        var req = new AuthDtos.ChangePasswordRequest("secret123", "newSecret123");
        
        assertThatThrownBy(() -> service.changePassword("nonexistent", req))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
                });
    }

    // ───────── fakes ─────────

    private static String fakeHash(String raw) {
        return "$2a$10$" + Integer.toHexString(raw.hashCode()) + "salt22charsfilled22chars22";
    }

    private static ApiException catchApi(Runnable action) {
        try {
            action.run();
            throw new AssertionError("Expected ApiException not thrown");
        } catch (ApiException e) {
            return e;
        }
    }

    /** Fake repository extending UserRepository so AuthService accepts it. */
    private static class FakeUserRepository extends UserRepository {
        final Map<String, User> byUsername = new HashMap<>();
        final java.util.List<User> savedUsers = new java.util.ArrayList<>();
        private int nextId = 0;

        FakeUserRepository() {
            super((UserJpaRepository) null);
        }

        void reset() {
            byUsername.clear();
            savedUsers.clear();
            nextId = 0;
        }

        @Override
        public User save(String username, String passwordHash, String displayName) {
            var u = new User("u_fake" + (++nextId), username, passwordHash, displayName, Instant.parse("2026-05-14T08:00:00Z"), null, null);
            byUsername.put(username.toLowerCase(), u);
            savedUsers.add(u);
            return u;
        }

        @Override
        public java.util.Optional<User> findByUsername(String username) {
            return java.util.Optional.ofNullable(byUsername.get(username == null ? null : username.toLowerCase()));
        }

        @Override
        public java.util.Optional<User> findById(String id) {
            return savedUsers.stream().filter(u -> u.id().equals(id)).findFirst();
        }

        @Override
        public void updatePassword(String userId, String newPasswordHash, boolean mustChangePassword) {
            for (int i = 0; i < savedUsers.size(); i++) {
                var u = savedUsers.get(i);
                if (u.id().equals(userId)) {
                    var updated = new User(u.id(), u.username(), newPasswordHash, u.displayName(), u.createdAt(),
                            u.avatarBaseKey(), u.avatarMime(),
                            u.department(), u.jobTitle(), u.workEmail(), u.role(), u.deactivatedAt(),
                            mustChangePassword);
                    savedUsers.set(i, updated);
                    byUsername.put(u.username().toLowerCase(), updated);
                    return;
                }
            }
            throw new IllegalArgumentException("User not found");
        }

        @Override
        public boolean existsByUsername(String username) {
            return findByUsername(username).isPresent();
        }
    }

    private static class FakePasswordHasher extends PasswordHasher {
        int hashCallCount = 0;
        int spendMatchTimeCallCount = 0;

        @Override
        public void spendMatchTime(String rawPassword) {
            spendMatchTimeCallCount++;
        }

        @Override
        public String hash(String rawPassword) {
            hashCallCount++;
            return fakeHash(rawPassword);
        }

        @Override
        public boolean matches(String rawPassword, String stored) {
            return fakeHash(rawPassword).equals(stored);
        }
    }

    private static class FakeJwtService extends AppJwtService {
        FakeJwtService() {
            super(new com.example.chat.config.AppProperties(
                    new com.example.chat.config.AppProperties.Jwt(
                            "test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 10080, 30, 5),
                    new com.example.chat.config.AppProperties.Cors(java.util.List.of()),
                    com.example.chat.config.AppProperties.defaultMessageActions(),
                    com.example.chat.config.AppProperties.defaultTyping(),
                    null,
                    new com.example.chat.config.AppProperties.ReadReceipts(50)));
        }

        @Override
        public String issue(String userId, String username) {
            return issue(userId, username, false);
        }

        /** Mã phiên của token phát gần nhất — để kiểm refresh giữ nguyên phiên. */
        String lastIssuedSessionId;

        @Override
        public String issue(String userId, String username, boolean mustChangePassword) {
            return issue(userId, username, mustChangePassword, null);
        }

        @Override
        public String issue(String userId, String username, boolean mustChangePassword, String sessionId) {
            return issue(userId, username, mustChangePassword, false, sessionId);
        }

        @Override
        public String issue(String userId, String username, boolean mustChangePassword,
                            boolean twoFactorSetupRequired, String sessionId) {
            lastIssuedSessionId = sessionId;
            return "token-for-" + username + (mustChangePassword ? "-must-change" : "");
        }

        @Override
        public int ttlSeconds() {
            return 604800;
        }
    }
}
