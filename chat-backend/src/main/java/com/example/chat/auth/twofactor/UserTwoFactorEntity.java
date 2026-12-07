package com.example.chat.auth.twofactor;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/** Một dòng {@code user_two_factor} (V85). Secret luôn ở dạng đã mã hoá. */
@Entity
@Table(name = "user_two_factor")
class UserTwoFactorEntity {

    @Id
    @Column(name = "user_id", length = 40)
    private String userId;

    @Column(name = "secret_encrypted")
    private String secretEncrypted;

    @Column(name = "pending_secret_encrypted")
    private String pendingSecretEncrypted;

    @Column(name = "enabled_at")
    private Instant enabledAt;

    @Column(name = "last_used_step")
    private Long lastUsedStep;

    protected UserTwoFactorEntity() {}

    UserTwoFactorEntity(String userId) {
        this.userId = userId;
    }

    boolean isEnabled() {
        return enabledAt != null;
    }

    /** Bắt đầu thiết lập lại: secret mới chờ xác nhận, secret đang dùng (nếu có) vẫn giữ. */
    void startSetup(String encryptedPendingSecret) {
        this.pendingSecretEncrypted = encryptedPendingSecret;
    }

    /** Secret chờ đã được xác nhận bằng một mã đúng → thành secret chính thức. */
    void activatePendingSecret(Instant now, long usedStep) {
        this.secretEncrypted = pendingSecretEncrypted;
        this.pendingSecretEncrypted = null;
        this.enabledAt = now;
        this.lastUsedStep = usedStep;
    }

    void markStepUsed(long step) {
        this.lastUsedStep = step;
    }

    String getUserId() { return userId; }
    String getSecretEncrypted() { return secretEncrypted; }
    String getPendingSecretEncrypted() { return pendingSecretEncrypted; }
    Instant getEnabledAt() { return enabledAt; }
    Long getLastUsedStep() { return lastUsedStep; }
}
