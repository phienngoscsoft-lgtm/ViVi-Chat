package com.example.chat.notification;

import jakarta.persistence.*;
import java.time.Instant;

@Entity
@Table(name = "device_tokens")
public class DeviceTokenEntity {

    @Id
    @Column(length = 500)
    private String token;

    @Column(name = "user_id", nullable = false, length = 40)
    private String userId;

    @Column(nullable = false, length = 50)
    private String platform;

    @Column(name = "last_seen_at", nullable = false)
    private Instant lastSeenAt;

    /**
     * versionCode của bản app trên máy này. {@code null} với bản app cũ chưa gửi số
     * lên — coi như đã lạc hậu, vì đó đúng là điều duy nhất ta biết về nó.
     */
    @Column(name = "app_version")
    private Integer appVersion;

    /**
     * Phiên đăng nhập đã đăng ký máy này (V79) — phiên bị đá thì máy thôi nhận push.
     * {@code null} với máy đăng ký trước V79 hoặc bằng token không gắn phiên.
     */
    @Column(name = "session_id", length = 36)
    private String sessionId;

    /**
     * Token PushKit (VoIP) của iPhone này (V81) — kênh duy nhất đánh thức được app đã
     * tắt để đổ chuông cuộc gọi. {@code null} với máy Android và iPhone chưa đăng ký.
     */
    @Column(name = "voip_token", length = 200)
    private String voipToken;

    protected DeviceTokenEntity() {}

    public DeviceTokenEntity(String token, String userId, String platform, Instant lastSeenAt) {
        this(token, userId, platform, lastSeenAt, null);
    }

    public DeviceTokenEntity(String token, String userId, String platform, Instant lastSeenAt, Integer appVersion) {
        this.token = token;
        this.userId = userId;
        this.platform = platform;
        this.lastSeenAt = lastSeenAt;
        this.appVersion = appVersion;
    }

    public String getToken() {
        return token;
    }

    public void setToken(String token) {
        this.token = token;
    }

    public String getUserId() {
        return userId;
    }

    public void setUserId(String userId) {
        this.userId = userId;
    }

    public String getPlatform() {
        return platform;
    }

    public void setPlatform(String platform) {
        this.platform = platform;
    }

    public Instant getLastSeenAt() {
        return lastSeenAt;
    }

    public void setLastSeenAt(Instant lastSeenAt) {
        this.lastSeenAt = lastSeenAt;
    }

    public Integer getAppVersion() {
        return appVersion;
    }

    public void setAppVersion(Integer appVersion) {
        this.appVersion = appVersion;
    }

    public String getSessionId() {
        return sessionId;
    }

    public void setSessionId(String sessionId) {
        this.sessionId = sessionId;
    }

    public String getVoipToken() {
        return voipToken;
    }

    public void setVoipToken(String voipToken) {
        this.voipToken = voipToken;
    }
}
