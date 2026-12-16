package com.example.chat.auth;

import com.example.chat.user.SessionRevocationReason;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Một phiên đăng nhập có thể tự gia hạn. Chỉ giữ SHA-256 của refresh token (V74) —
 * chuỗi token thật chỉ nằm ở client; băm/tra do {@link RefreshTokenRepository} lo.
 *
 * <p>{@code tokenHash} đổi mỗi lượt xoay vòng; {@code sessionId} thì không (V79) — nó
 * là thứ access token mang theo (claim {@code sid}) để filter biết phiên còn sống.
 */
@Entity
@Table(name = "refresh_tokens")
public class RefreshTokenEntity {

    @Id
    @Column(name = "token_hash")
    private String tokenHash;

    /**
     * Token liền trước của phiên (V86) — máy mất phản hồi lượt xoay vòng gần nhất vẫn
     * cầm token này. Chỉ đổi qua câu UPDATE của {@link RefreshTokenJpaRepository}.
     */
    @Column(name = "previous_token_hash", insertable = false, updatable = false)
    private String previousTokenHash;

    @Column(name = "session_id", nullable = false, updatable = false)
    private String sessionId;

    @Column(name = "user_id", nullable = false)
    private String userId;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    /** Lúc bắt đầu phiên — không đổi khi xoay vòng token. */
    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    @Column(name = "revoked_at")
    private Instant revokedAt;

    @Enumerated(EnumType.STRING)
    @Column(name = "revoked_reason")
    private SessionRevocationReason revokedReason;

    protected RefreshTokenEntity() {}

    RefreshTokenEntity(String tokenHash, String sessionId, String userId, Instant expiresAt) {
        this.tokenHash = tokenHash;
        this.sessionId = sessionId;
        this.userId = userId;
        this.expiresAt = expiresAt;
        this.createdAt = Instant.now();
    }

    public String getTokenHash() { return tokenHash; }
    public String getPreviousTokenHash() { return previousTokenHash; }
    public String getSessionId() { return sessionId; }
    public String getUserId() { return userId; }
    public Instant getExpiresAt() { return expiresAt; }
    public Instant getCreatedAt() { return createdAt; }
    public Instant getRevokedAt() { return revokedAt; }
    public SessionRevocationReason getRevokedReason() { return revokedReason; }

    public boolean isRevoked() {
        return revokedAt != null;
    }
}
