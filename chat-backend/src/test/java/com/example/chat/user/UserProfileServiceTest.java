package com.example.chat.user;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.*;

@DisplayName("UserProfileService — cập nhật hồ sơ cá nhân")
class UserProfileServiceTest {

    private static final String USER_ID = "u1";

    private UserRepository userRepository;
    private DisplayNameChangePropagator propagator;
    private UserProfileService service;

    @BeforeEach
    void setUp() {
        userRepository = mock(UserRepository.class);
        propagator = mock(DisplayNameChangePropagator.class);
        service = new UserProfileService(userRepository, propagator);
    }

    private User userNamed(String displayName) {
        return new User(USER_ID, "phiennv", "hash", displayName, Instant.now(), null, null);
    }

    private void givenCurrentDisplayName(String current) {
        when(userRepository.findById(USER_ID)).thenReturn(Optional.of(userNamed(current)));
    }

    private void givenUpdateReturns(String displayName) {
        when(userRepository.updateProfile(anyString(), anyString(), any(), any(), any()))
                .thenReturn(userNamed(displayName));
    }

    @Nested
    @DisplayName("Đổi tên hiển thị")
    class DisplayNameChanged {

        @Test
        @DisplayName("Tên mới khác tên cũ → lan tin đi toàn hệ thống")
        void shouldPropagate_whenDisplayNameChanged() {
            // given
            givenCurrentDisplayName("Tên cũ");
            givenUpdateReturns("Tên mới");

            // when
            User updated = service.updateProfile(USER_ID, "Tên mới", null, null, null);

            // then
            assertThat(updated.displayName()).isEqualTo("Tên mới");
            verify(propagator).propagate(USER_ID, "Tên mới");
        }

        @Test
        @DisplayName("Tên giữ nguyên, chỉ sửa phòng ban → không lan tin (tránh sự kiện rỗng)")
        void shouldNotPropagate_whenOnlyDepartmentChanged() {
            givenCurrentDisplayName("Tên cũ");
            givenUpdateReturns("Tên cũ");

            service.updateProfile(USER_ID, "Tên cũ", "Phòng Kỹ thuật", null, null);

            verify(propagator, never()).propagate(anyString(), anyString());
        }

        @Test
        @DisplayName("Hồ sơ chưa có trong CSDL trước đó → vẫn coi là đổi tên và lan tin")
        void shouldPropagate_whenPreviousProfileMissing() {
            when(userRepository.findById(USER_ID)).thenReturn(Optional.empty());
            givenUpdateReturns("Tên mới");

            service.updateProfile(USER_ID, "Tên mới", null, null, null);

            verify(propagator).propagate(USER_ID, "Tên mới");
        }
    }
}
