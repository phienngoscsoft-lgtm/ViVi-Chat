package com.example.chat.notification;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.Mockito;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("DeviceTokenService - Quản lý token thiết bị")
class DeviceTokenServiceTest {

    private DeviceTokenRepository deviceTokenRepo;
    private DeviceTokenService deviceTokenService;

    @BeforeEach
    void setUp() {
        deviceTokenRepo = mock(DeviceTokenRepository.class);
        deviceTokenService = new DeviceTokenService(deviceTokenRepo);
    }

    @Test
    @DisplayName("Đăng ký token mới -> Tạo mới bản ghi trong database")
    void shouldRegisterNewToken() {
        // given
        String userId = "u_user1";
        String token = "fcm_token_xyz";
        String platform = "android";

        when(deviceTokenRepo.findByToken(token)).thenReturn(Optional.empty());

        // when
        deviceTokenService.registerToken(userId, "sess-phone", token, platform, null);

        // then
        ArgumentCaptor<DeviceTokenEntity> captor = ArgumentCaptor.forClass(DeviceTokenEntity.class);
        verify(deviceTokenRepo, times(1)).save(captor.capture());
        DeviceTokenEntity saved = captor.getValue();
        assertThat(saved.getUserId()).isEqualTo(userId);
        assertThat(saved.getToken()).isEqualTo(token);
        assertThat(saved.getPlatform()).isEqualTo(platform);
        assertThat(saved.getLastSeenAt()).isNotNull();
        assertThat(saved.getSessionId()).as("máy gắn với phiên đã đăng ký nó").isEqualTo("sess-phone");
    }

    @Test
    @DisplayName("Đăng ký token đã tồn tại nhưng cho user khác -> Cập nhật sang user mới")
    void shouldReassignTokenToNewUser() {
        // given
        String oldUserId = "u_user_old";
        String newUserId = "u_user_new";
        String token = "fcm_token_xyz";
        String platform = "ios";

        DeviceTokenEntity existingEntity = new DeviceTokenEntity(token, oldUserId, platform, Instant.now().minusSeconds(100));
        when(deviceTokenRepo.findByToken(token)).thenReturn(Optional.of(existingEntity));

        // when
        deviceTokenService.registerToken(newUserId, "sess-new-user", token, platform, null);

        // then
        ArgumentCaptor<DeviceTokenEntity> captor = ArgumentCaptor.forClass(DeviceTokenEntity.class);
        verify(deviceTokenRepo, times(1)).save(captor.capture());
        DeviceTokenEntity saved = captor.getValue();
        assertThat(saved.getUserId()).isEqualTo(newUserId);
        assertThat(saved.getToken()).isEqualTo(token);
        assertThat(saved.getPlatform()).isEqualTo(platform);
        assertThat(saved.getSessionId()).isEqualTo("sess-new-user");
    }

    @Test
    @DisplayName("Hủy đăng ký token đúng sở hữu -> Xóa bản ghi khỏi database")
    void shouldUnregisterTokenOwnedByUser() {
        // given
        String userId = "u_user1";
        String token = "fcm_token_xyz";
        String platform = "android";

        DeviceTokenEntity existingEntity = new DeviceTokenEntity(token, userId, platform, Instant.now());
        when(deviceTokenRepo.findByToken(token)).thenReturn(Optional.of(existingEntity));

        // when
        deviceTokenService.unregisterToken(userId, token);

        // then
        verify(deviceTokenRepo, times(1)).delete(existingEntity);
    }

    @Test
    @DisplayName("Hủy đăng ký token nhưng token thuộc user khác -> Không xóa bản ghi")
    void shouldNotUnregisterTokenOwnedByDifferentUser() {
        // given
        String userId = "u_user1";
        String ownerId = "u_owner";
        String token = "fcm_token_xyz";
        String platform = "android";

        DeviceTokenEntity existingEntity = new DeviceTokenEntity(token, ownerId, platform, Instant.now());
        when(deviceTokenRepo.findByToken(token)).thenReturn(Optional.of(existingEntity));

        // when
        deviceTokenService.unregisterToken(userId, token);

        // then
        verify(deviceTokenRepo, never()).delete(any());
    }

    @Test
    @DisplayName("Xóa token không hợp lệ (self-healing) -> Xóa thẳng theo token, không cần kiểm tra chủ sở hữu")
    void deleteInvalidToken_removesTokenDirectly() {
        // given — token bị FCM báo chết (UNREGISTERED / SENDER_ID_MISMATCH)
        String deadToken = "fcm_token_da_chet";

        // when
        deviceTokenService.deleteInvalidToken(deadToken);

        // then
        verify(deviceTokenRepo, times(1)).deleteByToken(deadToken);
    }

    @Test
    @DisplayName("Đá phiên → chỉ gỡ máy đăng ký bằng phiên đó, trả token để gửi lời báo cuối")
    void removeDevicesOfSessions_removesOnlyThoseSessions() {
        // given — laptop cũ của alice vừa bị đẩy ra
        var evictedSessions = List.of("sess-alice-old-laptop");
        var evictedDevice = new DeviceTokenEntity("fcm-old-laptop", "u_alice", "android", Instant.now());
        when(deviceTokenRepo.findBySessionIds(evictedSessions)).thenReturn(List.of(evictedDevice));

        // when
        List<String> removed = deviceTokenService.removeDevicesOfSessions(evictedSessions);

        // then
        assertThat(removed).containsExactly("fcm-old-laptop");
        verify(deviceTokenRepo).deleteBySessionIds(evictedSessions);
        verify(deviceTokenRepo, never()).deleteByUserId(anyString());
    }

    @Test
    @DisplayName("Phiên bị đá chưa đăng ký máy nhận push nào (desktop/web) → không xoá gì")
    void removeDevicesOfSessions_noDevices_deletesNothing() {
        var evictedSessions = List.of("sess-alice-web");
        when(deviceTokenRepo.findBySessionIds(evictedSessions)).thenReturn(List.of());

        assertThat(deviceTokenService.removeDevicesOfSessions(evictedSessions)).isEmpty();
        verify(deviceTokenRepo, never()).deleteBySessionIds(any());
    }

    @Test
    @DisplayName("iPhone đăng ký kèm token VoIP -> Lưu token VoIP và gỡ nó khỏi máy khác")
    void registerDevice_iosWithVoipToken_attachesTokenAndClearsOthers() {
        // given
        String fcmToken = "fcm_iphone";
        String voipToken = "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4";
        var saved = new DeviceTokenEntity(fcmToken, "u_user1", "ios", Instant.now());
        when(deviceTokenRepo.findByToken(fcmToken)).thenReturn(Optional.empty(), Optional.of(saved));

        // when
        deviceTokenService.registerDevice("u_user1", "sess-iphone",
                new DeviceRegistration(fcmToken, "ios", 6, voipToken));

        // then
        verify(deviceTokenRepo).clearVoipTokenFromOtherDevices(voipToken, fcmToken);
        assertThat(saved.getVoipToken()).isEqualTo(voipToken);
    }

    @Test
    @DisplayName("iPhone đăng ký lại KHÔNG kèm token VoIP -> Giữ nguyên token VoIP đã lưu")
    void registerDevice_iosWithoutVoipToken_keepsExistingVoipToken() {
        // given — PushKit cấp token muộn hơn lần đăng ký đầu sau khi mở app
        String fcmToken = "fcm_iphone";
        var existing = new DeviceTokenEntity(fcmToken, "u_user1", "ios", Instant.now());
        existing.setVoipToken("a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4");
        when(deviceTokenRepo.findByToken(fcmToken)).thenReturn(Optional.of(existing));

        // when
        deviceTokenService.registerDevice("u_user1", "sess-iphone",
                new DeviceRegistration(fcmToken, "ios", 6, null));

        // then
        assertThat(existing.getVoipToken())
                .as("thiếu token VoIP ở một lần đăng ký không có nghĩa là máy đã mất nó")
                .isEqualTo("a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4");
        verify(deviceTokenRepo, never()).clearVoipTokenFromOtherDevices(any(), any());
    }

    @Test
    @DisplayName("Android gửi kèm token VoIP -> Bỏ qua, không lưu")
    void registerDevice_androidWithVoipToken_ignoresVoipToken() {
        when(deviceTokenRepo.findByToken("fcm_android")).thenReturn(Optional.empty());

        deviceTokenService.registerDevice("u_user1", "sess-android",
                new DeviceRegistration("fcm_android", "android", 6, "a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4"));

        verify(deviceTokenRepo, never()).clearVoipTokenFromOtherDevices(any(), any());
    }

    @Test
    @DisplayName("APNs báo token VoIP chết -> Chỉ gỡ token VoIP, không xoá dòng thiết bị")
    void removeInvalidVoipToken_clearsOnlyVoipToken() {
        deviceTokenService.removeInvalidVoipToken("a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4");

        verify(deviceTokenRepo).clearVoipToken("a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4");
        verify(deviceTokenRepo, never()).deleteByToken(any());
    }
}
