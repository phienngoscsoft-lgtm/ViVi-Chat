package com.example.chat.auth;

import com.example.chat.user.SessionRevocationReason;

import java.time.Instant;

/**
 * Một phiên đăng nhập (claim {@code sid}) còn dùng được không, và nếu không thì vì sao.
 *
 * @param active           phiên còn trong {@code refresh_tokens} và chưa bị đá.
 * @param revocationReason vì sao phiên bị đá; {@code null} khi phiên không còn dòng nào
 *                         (người dùng tự đăng xuất, hoặc GC đã dọn) — không có gì cụ
 *                         thể hơn để nói.
 * @param revokedAt        lúc phiên bị đá; {@code null} cùng điều kiện trên.
 */
public record LoginSessionStatus(boolean active, SessionRevocationReason revocationReason, Instant revokedAt) {

    public static final LoginSessionStatus ACTIVE = new LoginSessionStatus(true, null, null);

    /** Phiên không còn dòng nào trong DB. */
    public static final LoginSessionStatus GONE = new LoginSessionStatus(false, null, null);

    static LoginSessionStatus of(RefreshTokenEntity session) {
        if (!session.isRevoked()) return ACTIVE;
        return new LoginSessionStatus(false, session.getRevokedReason(), session.getRevokedAt());
    }
}
