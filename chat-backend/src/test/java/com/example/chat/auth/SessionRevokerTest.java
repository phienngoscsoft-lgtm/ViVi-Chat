package com.example.chat.auth;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.task.BackgroundTaskService;
import com.example.chat.notification.DeviceTokenService;
import com.example.chat.user.AccountStatusCache;
import com.example.chat.user.SessionRevocationReason;
import com.example.chat.user.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import reactor.core.publisher.Mono;

import java.util.List;
import java.util.Map;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("Thu hồi phiên đăng nhập của một người dùng (SessionRevoker)")
class SessionRevokerTest {

    private static final String ALICE_ID = "u_alice";
    private static final List<String> ALICE_DEVICE_TOKENS = List.of("fcm-alice-phone", "fcm-alice-tablet");
    private static final List<String> ALICE_EVICTED_SESSIONS = List.of("sess-alice-old-laptop");
    private static final List<String> ALICE_EVICTED_DEVICE_TOKENS = List.of("fcm-alice-old-laptop");

    private UserRepository userRepository;
    private RefreshTokenRepository refreshTokenRepository;
    private DeviceTokenService deviceTokenService;
    private BackgroundTaskService backgroundTaskService;
    private AccountStatusCache accountStatusCache;
    private LoginSessionStatusCache loginSessionStatusCache;
    private CentrifugoClient centrifugoClient;
    private SessionRevoker revoker;

    @BeforeEach
    void setUp() {
        userRepository = mock(UserRepository.class);
        refreshTokenRepository = mock(RefreshTokenRepository.class);
        deviceTokenService = mock(DeviceTokenService.class);
        backgroundTaskService = mock(BackgroundTaskService.class);
        accountStatusCache = mock(AccountStatusCache.class);
        loginSessionStatusCache = mock(LoginSessionStatusCache.class);
        centrifugoClient = mock(CentrifugoClient.class);
        when(centrifugoClient.disconnect(anyString())).thenReturn(Mono.just(Map.of()));
        when(deviceTokenService.removeAllDevicesOf(ALICE_ID)).thenReturn(ALICE_DEVICE_TOKENS);
        when(deviceTokenService.removeDevicesOfSessions(ALICE_EVICTED_SESSIONS))
                .thenReturn(ALICE_EVICTED_DEVICE_TOKENS);

        revoker = new SessionRevoker(userRepository, refreshTokenRepository, deviceTokenService,
                backgroundTaskService, accountStatusCache, loginSessionStatusCache, centrifugoClient);
    }

    @Nested
    @DisplayName("Chấm dứt phiên trên mọi thiết bị")
    class EndsEverySession {

        @Test
        @DisplayName("Ghi mốc thu hồi kèm lý do, xoá refresh token, gỡ máy nhận push")
        void revoke_writesRevocationAndRemovesCredentials() {
            revoker.revokeAllSessions(ALICE_ID, SessionRevocationReason.PASSWORD_RESET);

            verify(userRepository).revokeSessions(ALICE_ID, SessionRevocationReason.PASSWORD_RESET);
            verify(refreshTokenRepository).deleteByUserId(ALICE_ID);
            verify(deviceTokenService).removeAllDevicesOf(ALICE_ID);
        }

        @Test
        @DisplayName("Không có transaction đang mở → làm mới cache và ngắt realtime ngay")
        void revoke_withoutTransaction_invalidatesCacheAndDisconnectsAtOnce() {
            revoker.revokeAllSessions(ALICE_ID, SessionRevocationReason.ACCOUNT_DEACTIVATED);

            verify(accountStatusCache).invalidate(ALICE_ID);
            verify(centrifugoClient).disconnect(ALICE_ID);
        }
    }

    @Nested
    @DisplayName("Đá riêng vài phiên (vượt giới hạn thiết bị)")
    class EndsSomeSessions {

        @Test
        @DisplayName("Đánh dấu phiên bị đá kèm lý do, chỉ gỡ máy push của phiên đó — không đụng mốc thu hồi toàn tài khoản")
        void revokeSessions_marksOnlyThoseSessions() {
            revoker.revokeSessions(ALICE_ID, ALICE_EVICTED_SESSIONS, SessionRevocationReason.DEVICE_LIMIT_REACHED);

            verify(refreshTokenRepository).markRevoked(ALICE_EVICTED_SESSIONS,
                    SessionRevocationReason.DEVICE_LIMIT_REACHED);
            verify(deviceTokenService).removeDevicesOfSessions(ALICE_EVICTED_SESSIONS);
            verify(userRepository, never()).revokeSessions(anyString(), any());
            verify(refreshTokenRepository, never()).deleteByUserId(anyString());
            verify(deviceTokenService, never()).removeAllDevicesOf(anyString());
        }

        @Test
        @DisplayName("Làm mới cache phiên và ngắt realtime (mã 3014) để máy bị đá xin token lại rồi nhận 403")
        void revokeSessions_invalidatesSessionCacheAndDisconnects() {
            revoker.revokeSessions(ALICE_ID, ALICE_EVICTED_SESSIONS, SessionRevocationReason.DEVICE_LIMIT_REACHED);

            verify(loginSessionStatusCache).invalidate("sess-alice-old-laptop");
            verify(centrifugoClient).disconnect(ALICE_ID);
            verify(accountStatusCache, never()).invalidate(anyString());
        }

        @Test
        @DisplayName("Máy bị đẩy ra nhận push báo lý do")
        void revokeSessions_alertsEvictedDevice() {
            revoker.revokeSessions(ALICE_ID, ALICE_EVICTED_SESSIONS, SessionRevocationReason.DEVICE_LIMIT_REACHED);

            verify(backgroundTaskService).enqueue(SessionRevocationAlertRunner.TASK_TYPE,
                    new SessionRevocationAlertRunner.Payload(
                            ALICE_EVICTED_DEVICE_TOKENS, SessionRevocationReason.DEVICE_LIMIT_REACHED));
        }

        @Test
        @DisplayName("Không có phiên nào cần đá → không làm gì, không ngắt realtime của ai")
        void revokeSessions_empty_doesNothing() {
            revoker.revokeSessions(ALICE_ID, List.of(), SessionRevocationReason.DEVICE_LIMIT_REACHED);

            verify(refreshTokenRepository, never()).markRevoked(any(), any());
            verify(centrifugoClient, never()).disconnect(anyString());
        }
    }

    @Nested
    @DisplayName("Push cảnh báo bảo mật")
    class SecurityAlert {

        @Test
        @DisplayName("Chính chủ đổi mật khẩu → xếp hàng cảnh báo tới đúng các máy vừa bị gỡ")
        void passwordChanged_enqueuesAlertForRemovedDevices() {
            revoker.revokeAllSessions(ALICE_ID, SessionRevocationReason.PASSWORD_CHANGED);

            verify(backgroundTaskService).enqueue(SessionRevocationAlertRunner.TASK_TYPE,
                    new SessionRevocationAlertRunner.Payload(
                            ALICE_DEVICE_TOKENS, SessionRevocationReason.PASSWORD_CHANGED));
        }

        @Test
        @DisplayName("Khoá tài khoản → không cảnh báo (khoá cố ý im lặng)")
        void accountDeactivated_doesNotAlert() {
            revoker.revokeAllSessions(ALICE_ID, SessionRevocationReason.ACCOUNT_DEACTIVATED);

            verify(backgroundTaskService, never()).enqueue(anyString(), any());
        }

        @Test
        @DisplayName("Người dùng không có máy nào nhận push → không xếp hàng tác vụ rỗng")
        void noRegisteredDevice_doesNotAlert() {
            when(deviceTokenService.removeAllDevicesOf(ALICE_ID)).thenReturn(List.of());

            revoker.revokeAllSessions(ALICE_ID, SessionRevocationReason.PASSWORD_RESET);

            verify(backgroundTaskService, never()).enqueue(anyString(), any());
        }
    }
}
