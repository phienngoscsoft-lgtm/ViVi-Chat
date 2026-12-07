package com.example.chat.auth.ldap;

import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import static com.example.chat.auth.ldap.LdapTestDirectory.ALICE_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.ALLOWED_GROUP_DN;
import static com.example.chat.auth.ldap.LdapTestDirectory.BOB_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.NONAME_PASSWORD;
import static com.example.chat.auth.ldap.LdapTestDirectory.SERVICE_PASSWORD;
import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("Xác thực với danh bạ LDAP (LdapAuthenticator)")
class LdapAuthenticatorTest {

    private static LdapTestDirectory directory;

    @BeforeAll
    static void startDirectory() {
        directory = new LdapTestDirectory();
        directory.start();
    }

    @AfterAll
    static void stopDirectory() {
        directory.stop();
    }

    private static LdapAuthenticator authenticator(String allowedGroupDn) {
        return new LdapAuthenticator(directory.properties(allowedGroupDn));
    }

    @Nested
    @DisplayName("Đăng nhập hợp lệ")
    class Valid {

        @Test
        @DisplayName("Đúng tên + mật khẩu domain → Authenticated kèm hồ sơ từ danh bạ")
        void authenticate_validCredentials_returnsIdentity() {
            // FR-003, FR-007: hồ sơ lấy từ danh bạ
            var result = authenticator(null).authenticate("alice", ALICE_PASSWORD);

            assertThat(result).isInstanceOf(LdapAuthResult.Authenticated.class);
            var identity = ((LdapAuthResult.Authenticated) result).identity();
            assertThat(identity.displayName()).isEqualTo("Alice Nguyễn");
            assertThat(identity.email()).isEqualTo("alice@congty.local");
            assertThat(identity.department()).isEqualTo("Phòng Kế toán");
            assertThat(identity.jobTitle()).isEqualTo("Kế toán trưởng");
        }

        @Test
        @DisplayName("Tên khác hoa thường (ALICE) → vẫn xác thực được")
        void authenticate_differentCase_authenticates() {
            assertThat(authenticator(null).authenticate("ALICE", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.Authenticated.class);
        }

        @Test
        @DisplayName("Thuộc nhóm được phép → Authenticated")
        void authenticate_memberOfAllowedGroup_authenticates() {
            assertThat(authenticator(ALLOWED_GROUP_DN).authenticate("alice", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.Authenticated.class);
        }

        @Test
        @DisplayName("Danh bạ thiếu displayName → hồ sơ trả null để nơi gọi dùng tên đăng nhập")
        void authenticate_missingDisplayName_returnsNullDisplayName() {
            var result = authenticator(null).authenticate("noname", NONAME_PASSWORD);

            assertThat(((LdapAuthResult.Authenticated) result).identity().displayName()).isNull();
        }
    }

    @Nested
    @DisplayName("Sai thông tin → InvalidCredentials")
    class Invalid {

        @Test
        @DisplayName("Sai mật khẩu")
        void authenticate_wrongPassword_invalid() {
            assertThat(authenticator(null).authenticate("alice", "wrong"))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
        }

        @Test
        @DisplayName("Tên không có trong danh bạ")
        void authenticate_unknownUser_invalid() {
            assertThat(authenticator(null).authenticate("ghost", "whatever"))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
        }

        @Test
        @DisplayName("Mật khẩu rỗng — không được coi là anonymous bind thành công")
        void authenticate_emptyPassword_invalid() {
            // FR-005
            assertThat(authenticator(null).authenticate("alice", ""))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
        }

        @Test
        @DisplayName("Tên đăng nhập '*' bị escape, không khớp lan sang người khác")
        void authenticate_wildcardUsername_invalid() {
            // FR-004: chống LDAP injection
            assertThat(authenticator(null).authenticate("*", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
            assertThat(authenticator(null).authenticate("al*", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
        }

        @Test
        @DisplayName("Tên chèn filter '*)(uid=*' bị escape")
        void authenticate_filterInjection_invalid() {
            assertThat(authenticator(null).authenticate("alice)(uid=*", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
        }

        @Test
        @DisplayName("Tên khớp hai người trong danh bạ → không đoán, coi là sai thông tin")
        void authenticate_ambiguousUser_invalid() {
            // FR-006
            assertThat(authenticator(null).authenticate("dup", "dup-pass"))
                    .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
        }
    }

    @Test
    @DisplayName("Đúng mật khẩu nhưng ngoài nhóm được phép → NotInAllowedGroup")
    void authenticate_notInAllowedGroup_denied() {
        // FR-011
        assertThat(authenticator(ALLOWED_GROUP_DN).authenticate("bob", BOB_PASSWORD))
                .isInstanceOf(LdapAuthResult.NotInAllowedGroup.class);
    }

    @Test
    @DisplayName("Ngoài nhóm nhưng SAI mật khẩu → vẫn là InvalidCredentials (không lộ thông tin nhóm)")
    void authenticate_notInGroupWrongPassword_invalid() {
        assertThat(authenticator(ALLOWED_GROUP_DN).authenticate("bob", "wrong"))
                .isInstanceOf(LdapAuthResult.InvalidCredentials.class);
    }

    @Nested
    @DisplayName("Lỗi hạ tầng → Unavailable")
    class Unavailable {

        @Test
        @DisplayName("Không có máy chủ ở địa chỉ cấu hình")
        void authenticate_serverDown_unavailable() {
            // FR-012
            var nobodyListening = new LdapAuthenticator(
                    directory.properties("ldap://127.0.0.1:1", SERVICE_PASSWORD, null));

            assertThat(nobodyListening.authenticate("alice", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.Unavailable.class);
        }

        @Test
        @DisplayName("Mật khẩu tài khoản dịch vụ sai → lỗi cấu hình, không đổ lỗi cho người dùng")
        void authenticate_wrongServicePassword_unavailable() {
            var misconfigured = new LdapAuthenticator(
                    directory.properties(directory.url(), "wrong-service-password", null));

            assertThat(misconfigured.authenticate("alice", ALICE_PASSWORD))
                    .isInstanceOf(LdapAuthResult.Unavailable.class);
        }
    }
}
