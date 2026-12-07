package com.example.chat.notification;

import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

@Repository
public class DeviceTokenRepository {

    private final DeviceTokenJpaRepository jpa;

    public DeviceTokenRepository(DeviceTokenJpaRepository jpa) {
        this.jpa = jpa;
    }

    public DeviceTokenEntity save(DeviceTokenEntity entity) {
        return jpa.save(entity);
    }

    public Optional<DeviceTokenEntity> findByToken(String token) {
        return jpa.findById(token);
    }

    public List<DeviceTokenEntity> findByUserId(String userId) {
        return jpa.findByUserId(userId);
    }

    public List<DeviceTokenEntity> findBySessionIds(Collection<String> sessionIds) {
        return jpa.findBySessionIdIn(sessionIds);
    }

    @Transactional
    public int deleteBySessionIds(Collection<String> sessionIds) {
        return jpa.deleteBySessionIdIn(sessionIds);
    }

    public void deleteByToken(String token) {
        jpa.deleteById(token);
    }

    public void delete(DeviceTokenEntity entity) {
        jpa.delete(entity);
    }

    @Transactional
    public int deleteByUserId(String userId) {
        return jpa.deleteByUserId(userId);
    }

    @Transactional
    public int deleteStaleOlderThan(Instant before) {
        return jpa.deleteStaleOlderThan(before);
    }

    public List<DeviceTokenEntity> findOutdatedOnPlatform(String platform, int versionCode) {
        return jpa.findOutdatedOnPlatform(platform, versionCode);
    }

    public List<String> findVoipTokensByUserId(String userId) {
        return jpa.findVoipTokensByUserId(userId);
    }

    @Transactional
    public int clearVoipTokenFromOtherDevices(String voipToken, String keepDeviceToken) {
        return jpa.clearVoipTokenFromOtherDevices(voipToken, keepDeviceToken);
    }

    @Transactional
    public int clearVoipToken(String voipToken) {
        return jpa.clearVoipToken(voipToken);
    }
}
