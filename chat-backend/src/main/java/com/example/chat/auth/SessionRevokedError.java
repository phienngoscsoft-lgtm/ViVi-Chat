package com.example.chat.auth;

import com.example.chat.common.ApiError;
import com.example.chat.common.logging.RequestTrace;
import com.example.chat.user.SessionRevocationReason;

import java.time.Instant;

/**
 * Thân lỗi 403 {@code SESSION_REVOKED}: đủ mọi trường của {@link ApiError} (client
 * đọc lỗi này như mọi lỗi khác), thêm lý do và thời điểm thu hồi.
 *
 * <p>Thời điểm đi dạng {@link Instant} chứ không ghép sẵn vào {@code message}: máy
 * chủ không biết múi giờ của người dùng, còn client thì biết.
 *
 * @param revocationReason {@code null} với lần thu hồi trước V68 — chưa lưu lý do.
 * @param revokedAt        mốc thu hồi, đã cắt xuống giây.
 */
public record SessionRevokedError(
        String error,
        String message,
        Instant timestamp,
        String traceId,
        SessionRevocationReason revocationReason,
        Instant revokedAt
) {
    public static SessionRevokedError of(String message, SessionRevocationReason revocationReason,
                                         Instant revokedAt) {
        return new SessionRevokedError(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE, message,
                Instant.now(), RequestTrace.current(), revocationReason, revokedAt);
    }
}
