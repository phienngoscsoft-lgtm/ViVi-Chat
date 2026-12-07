package com.example.chat.license;

import com.example.chat.common.ApiException;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("LicenseSeatGuard — hạn mức số người dùng theo license")
class LicenseSeatGuardTest {

    private LicenseCheckerService licenseChecker;
    private UserJpaRepository userRepository;
    private LicenseSeatGuard seatGuard;

    @BeforeEach
    void setUp() {
        licenseChecker = mock(LicenseCheckerService.class);
        userRepository = mock(UserJpaRepository.class);
        seatGuard = new LicenseSeatGuard(licenseChecker, userRepository);
    }

    @Nested
    @DisplayName("Còn chỗ trong hạn mức")
    class SeatAvailable {

        @Test
        @DisplayName("Đang dùng 199/200 → cho phép tạo tài khoản")
        void shouldAllow_whenBelowLimit() {
            when(licenseChecker.currentUserLimit()).thenReturn(Optional.of(200));
            when(userRepository.count()).thenReturn(199L);

            assertThatCode(() -> seatGuard.ensureSeatAvailable()).doesNotThrowAnyException();
        }

        @Test
        @DisplayName("License không giới hạn số người dùng → không cần đếm tài khoản")
        void shouldAllowWithoutCounting_whenNoLimitConfigured() {
            when(licenseChecker.currentUserLimit()).thenReturn(Optional.empty());

            assertThatCode(() -> seatGuard.ensureSeatAvailable()).doesNotThrowAnyException();
            verify(userRepository, never()).count();
        }
    }

    @Nested
    @DisplayName("Đã dùng hết hạn mức")
    class SeatExhausted {

        @Test
        @DisplayName("Đang dùng đúng 200/200 → 403 LICENSE_USER_LIMIT_REACHED")
        void shouldReject_whenLimitReached() {
            when(licenseChecker.currentUserLimit()).thenReturn(Optional.of(200));
            when(userRepository.count()).thenReturn(200L);

            assertThatThrownBy(() -> seatGuard.ensureSeatAvailable())
                    .isInstanceOf(ApiException.class)
                    .hasMessageContaining("200")
                    .extracting(e -> ((ApiException) e).getCode())
                    .isEqualTo(LicenseSeatGuard.LIMIT_REACHED_CODE);
        }

        @Test
        @DisplayName("Số tài khoản đã vượt hạn mức (gia hạn xuống gói nhỏ hơn) → vẫn chặn tạo mới")
        void shouldReject_whenAlreadyOverLimit() {
            when(licenseChecker.currentUserLimit()).thenReturn(Optional.of(50));
            when(userRepository.count()).thenReturn(320L);

            assertThatThrownBy(() -> seatGuard.ensureSeatAvailable())
                    .isInstanceOf(ApiException.class);
        }
    }
}
