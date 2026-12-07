package com.example.chat.notification;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.time.Instant;
import java.util.Collection;
import java.util.List;

@Service
public class DeviceTokenService {

    private static final Logger log = LoggerFactory.getLogger(DeviceTokenService.class);

    private final DeviceTokenRepository deviceTokenRepo;

    public DeviceTokenService(DeviceTokenRepository deviceTokenRepo) {
        this.deviceTokenRepo = deviceTokenRepo;
    }

    /**
     * @param sessionId  phiên đăng nhập đang đăng ký máy này; {@code null} khi access
     *                   token không gắn phiên (phát trước V79). Phiên bị đá thì máy thôi
     *                   nhận push.
     * @param appVersion versionCode của bản app trên máy này; {@code null} với bản app
     *                   cũ chưa gửi số lên. Dùng để chỉ đẩy push "có bản mới" tới đúng
     *                   máy đang lạc hậu.
     */
    @Transactional
    public void registerToken(String userId, String sessionId, String token, String platform,
                              Integer appVersion) {
        var existingOpt = deviceTokenRepo.findByToken(token);
        if (existingOpt.isPresent()) {
            var existing = existingOpt.get();
            if (!existing.getUserId().equals(userId)) {
                log.info("Reassigning device token from userId={} to userId={} on platform={}", 
                        existing.getUserId(), userId, platform);
                existing.setUserId(userId);
            }
            existing.setPlatform(platform);
            existing.setSessionId(sessionId);
            existing.setLastSeenAt(Instant.now());
            // Máy vừa cập nhật xong phải được ghi nhận ngay, nếu không nó tiếp tục nhận
            // push "có bản mới" cho chính bản nó đang chạy.
            if (appVersion != null) {
                existing.setAppVersion(appVersion);
            }
            deviceTokenRepo.save(existing);
        } else {
            log.info("Registering new device token for userId={} on platform={}", userId, platform);
            var deviceToken = new DeviceTokenEntity(token, userId, platform, Instant.now(), appVersion);
            deviceToken.setSessionId(sessionId);
            deviceTokenRepo.save(deviceToken);
        }
    }

    /**
     * Đăng ký một máy nhận push, kèm token VoIP nếu máy có.
     *
     * <p>Token VoIP {@code null} nghĩa là "lần này máy không gửi" chứ không phải "máy đã
     * mất token": PushKit cấp token muộn hơn lần đăng ký đầu tiên sau khi mở app, nên xoá
     * theo {@code null} sẽ làm iPhone mất chuông cho tới khi nó đăng ký lại.
     */
    @Transactional
    public void registerDevice(String userId, String sessionId, DeviceRegistration device) {
        registerToken(userId, sessionId, device.token(), device.platform(), device.appVersion());
        if (device.hasVoipToken()) {
            attachVoipToken(device.token(), device.voipToken());
        }
    }

    private void attachVoipToken(String deviceToken, String voipToken) {
        deviceTokenRepo.clearVoipTokenFromOtherDevices(voipToken, deviceToken);
        deviceTokenRepo.findByToken(deviceToken).ifPresent(device -> {
            device.setVoipToken(voipToken);
            deviceTokenRepo.save(device);
        });
    }

    @Transactional
    public void unregisterToken(String userId, String token) {
        var existingOpt = deviceTokenRepo.findByToken(token);
        if (existingOpt.isPresent()) {
            var existing = existingOpt.get();
            if (existing.getUserId().equals(userId)) {
                log.info("Unregistering device token for userId={}", userId);
                deviceTokenRepo.delete(existing);
            } else {
                log.warn("Unregister attempt for token failed: token belongs to different user");
            }
        }
    }

    public List<DeviceTokenEntity> getTokensForUser(String userId) {
        return deviceTokenRepo.findByUserId(userId);
    }

    /** Token VoIP của mọi iPhone người này đang đăng nhập. */
    public List<String> getVoipTokensForUser(String userId) {
        return deviceTokenRepo.findVoipTokensByUserId(userId);
    }

    /**
     * Gỡ token VoIP mà APNs báo không còn dùng được (self-healing). Chỉ gỡ token VoIP:
     * token FCM của cùng máy có vòng đời riêng và vẫn nhận thông báo tin nhắn.
     */
    @Transactional
    public void removeInvalidVoipToken(String voipToken) {
        log.info("Gỡ token VoIP không hợp lệ khỏi DB (self-healing)");
        deviceTokenRepo.clearVoipToken(voipToken);
    }

    /**
     * Gỡ mọi thiết bị của người dùng khỏi danh sách nhận push — dùng khi mọi phiên
     * đăng nhập của họ bị thu hồi. Máy đã bị đăng xuất mà còn nhận push thì nội dung
     * tin nhắn vẫn hiện trên màn khoá của nó.
     *
     * <p>Máy nào còn phiên hợp lệ (người vừa tự đổi mật khẩu) sẽ tự đăng ký lại.
     *
     * @return token của các máy vừa bị gỡ, để còn gửi cho chúng một lời báo cuối cùng.
     */
    @Transactional
    public List<String> removeAllDevicesOf(String userId) {
        List<String> tokens = deviceTokenRepo.findByUserId(userId).stream()
                .map(DeviceTokenEntity::getToken)
                .toList();
        if (!tokens.isEmpty()) {
            deviceTokenRepo.deleteByUserId(userId);
            log.info("Gỡ {} thiết bị nhận push của userId={} sau khi thu hồi phiên", tokens.size(), userId);
        }
        return tokens;
    }

    /**
     * Gỡ các máy đã đăng ký push bằng những phiên vừa bị đá — máy khác của cùng người
     * dùng vẫn nhận push bình thường.
     *
     * @return token của các máy vừa bị gỡ, để còn gửi cho chúng một lời báo cuối cùng.
     */
    @Transactional
    public List<String> removeDevicesOfSessions(Collection<String> sessionIds) {
        List<String> tokens = deviceTokenRepo.findBySessionIds(sessionIds).stream()
                .map(DeviceTokenEntity::getToken)
                .toList();
        if (!tokens.isEmpty()) {
            deviceTokenRepo.deleteBySessionIds(sessionIds);
            log.info("Gỡ {} thiết bị nhận push sau khi đá {} phiên", tokens.size(), sessionIds.size());
        }
        return tokens;
    }

    /** Token của các máy trên {@code platform} đang chạy bản cũ hơn {@code versionCode}. */
    public List<DeviceTokenEntity> getOutdatedTokensOnPlatform(String platform, int versionCode) {
        return deviceTokenRepo.findOutdatedOnPlatform(platform, versionCode);
    }

    /**
     * Xoá token mà FCM báo là không còn dùng được vĩnh viễn (self-healing): app đã
     * gỡ / token hết hạn ({@code UNREGISTERED}) hoặc token thuộc Firebase project
     * khác ({@code SENDER_ID_MISMATCH}). Xoá luôn để lần gửi sau không phí gọi FCM
     * bằng token chết và không tích tụ token rác trong DB.
     */
    @Transactional
    public void deleteInvalidToken(String token) {
        log.info("Xoá device token không hợp lệ khỏi DB (self-healing)");
        deviceTokenRepo.deleteByToken(token);
    }
}
