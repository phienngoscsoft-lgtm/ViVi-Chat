package com.example.chat.auth.twofactor;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/** Một mã dự phòng dùng một lần ({@code user_recovery_codes}, V85). Chỉ giữ SHA-256 của mã. */
@Entity
@Table(name = "user_recovery_codes")
class RecoveryCodeEntity {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "user_id", nullable = false, length = 40)
    private String userId;

    @Column(name = "code_hash", nullable = false, length = 64)
    private String codeHash;

    @Column(name = "used_at")
    private Instant usedAt;

    protected RecoveryCodeEntity() {}

    RecoveryCodeEntity(String userId, String codeHash) {
        this.userId = userId;
        this.codeHash = codeHash;
    }

    void markUsed(Instant now) {
        this.usedAt = now;
    }

    String getCodeHash() { return codeHash; }
    Instant getUsedAt() { return usedAt; }
}
