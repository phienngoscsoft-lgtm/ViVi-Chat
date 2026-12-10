package com.example.chat.user;

import com.example.chat.audit.AuditRecorder;
import com.example.chat.common.ApiException;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("AdminAccessGuard — chốt quyền quản trị duy nhất (048)")
class AdminAccessGuardTest {

    private final UserRepository users = mock(UserRepository.class);
    private final AuditRecorder auditRecorder = mock(AuditRecorder.class);
    private final AdminAccessGuard guard = new AdminAccessGuard(users, auditRecorder);

    private static User userWith(String id, UserRole role, Instant deactivatedAt) {
        return new User(id, id, "hash", id, Instant.EPOCH, null, null, null, null, null,
                role, deactivatedAt, false);
    }

    @Test
    @DisplayName("Admin đang hoạt động → cho qua, không ghi lần bị từ chối")
    void shouldAllow_whenCallerIsActiveAdmin() {
        when(users.findById("u_admin")).thenReturn(Optional.of(userWith("u_admin", UserRole.ADMIN, null)));

        assertThatCode(() -> guard.requireActiveAdmin("u_admin")).doesNotThrowAnyException();
        verify(auditRecorder, never()).recordAdminAccessDenied(any());
    }

    @Test
    @DisplayName("Người dùng thường → 403 FORBIDDEN và ghi ADMIN_ACCESS_DENIED cho đúng người gọi")
    void shouldRejectAndRecord_whenCallerIsNotAdmin() {
        // FR-017
        when(users.findById("u_alice")).thenReturn(Optional.of(userWith("u_alice", UserRole.USER, null)));

        assertThatThrownBy(() -> guard.requireActiveAdmin("u_alice"))
                .isInstanceOf(ApiException.class)
                .hasMessageContaining("quản trị");
        verify(auditRecorder).recordAdminAccessDenied("u_alice");
    }

    @Test
    @DisplayName("Admin đã bị khoá → 403 và ghi ADMIN_ACCESS_DENIED")
    void shouldRejectAndRecord_whenAdminIsDeactivated() {
        when(users.findById("u_old_admin"))
                .thenReturn(Optional.of(userWith("u_old_admin", UserRole.ADMIN, Instant.EPOCH)));

        assertThatThrownBy(() -> guard.requireActiveAdmin("u_old_admin")).isInstanceOf(ApiException.class);
        verify(auditRecorder).recordAdminAccessDenied("u_old_admin");
    }

    @Test
    @DisplayName("Thiếu token → 401, không ghi nhật ký vì chưa biết là ai")
    void shouldRejectWithoutRecording_whenTokenMissing() {
        assertThatThrownBy(() -> guard.requireActiveAdmin(null)).isInstanceOf(ApiException.class);
        verify(auditRecorder, never()).recordAdminAccessDenied(any());
    }
}
