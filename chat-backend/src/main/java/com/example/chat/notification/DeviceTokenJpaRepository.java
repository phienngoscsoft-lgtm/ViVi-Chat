package com.example.chat.notification;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import java.time.Instant;
import java.util.Collection;
import java.util.List;

public interface DeviceTokenJpaRepository extends JpaRepository<DeviceTokenEntity, String> {
    List<DeviceTokenEntity> findByUserId(String userId);

    List<DeviceTokenEntity> findBySessionIdIn(Collection<String> sessionIds);

    @Modifying
    @Query("DELETE FROM DeviceTokenEntity d WHERE d.sessionId IN :sessionIds")
    int deleteBySessionIdIn(@Param("sessionIds") Collection<String> sessionIds);

    @Modifying
    @Query("DELETE FROM DeviceTokenEntity d WHERE d.userId = :userId")
    int deleteByUserId(@Param("userId") String userId);

    /**
     * GC (DB-03): xoá cứng các device token đã "nguội" — {@code last_seen_at} cũ hơn
     * {@code before}. Dùng index {@code idx_device_tokens_last_seen_at}.
     */
    @Modifying
    @Query("DELETE FROM DeviceTokenEntity d WHERE d.lastSeenAt < :before")
    int deleteStaleOlderThan(@Param("before") Instant before);

    /**
     * Thiết bị của một nền tảng đang chạy bản cũ hơn {@code versionCode}.
     *
     * <p>{@code appVersion IS NULL} cũng tính là cũ: đó là máy chạy bản app ra đời
     * trước tính năng này nên không gửi số lên — chắc chắn không phải bản mới nhất.
     */
    @Query("SELECT d FROM DeviceTokenEntity d WHERE d.platform = :platform "
            + "AND (d.appVersion IS NULL OR d.appVersion < :versionCode)")
    List<DeviceTokenEntity> findOutdatedOnPlatform(@Param("platform") String platform,
                                                   @Param("versionCode") int versionCode);

    /** Token VoIP của mọi iPhone người này đang đăng nhập — mỗi token một lần. */
    @Query("SELECT DISTINCT d.voipToken FROM DeviceTokenEntity d "
            + "WHERE d.userId = :userId AND d.voipToken IS NOT NULL")
    List<String> findVoipTokensByUserId(@Param("userId") String userId);

    /**
     * Gỡ một token VoIP khỏi mọi máy đang giữ nó, trừ máy {@code keepDeviceToken} — một
     * iPhone chỉ được đổ chuông qua đúng một dòng, nếu không cài lại app (token FCM đổi,
     * token VoIP giữ nguyên) sẽ để lại dòng cũ cùng nhận push.
     */
    @Modifying
    @Query("UPDATE DeviceTokenEntity d SET d.voipToken = NULL "
            + "WHERE d.voipToken = :voipToken AND d.token <> :keepDeviceToken")
    int clearVoipTokenFromOtherDevices(@Param("voipToken") String voipToken,
                                       @Param("keepDeviceToken") String keepDeviceToken);

    /** Gỡ một token VoIP mà APNs báo đã chết; dòng token FCM của máy vẫn giữ nguyên. */
    @Modifying
    @Query("UPDATE DeviceTokenEntity d SET d.voipToken = NULL WHERE d.voipToken = :voipToken")
    int clearVoipToken(@Param("voipToken") String voipToken);
}
