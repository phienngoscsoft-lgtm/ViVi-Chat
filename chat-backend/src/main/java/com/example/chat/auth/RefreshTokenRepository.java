package com.example.chat.auth;

import com.example.chat.user.SessionRevocationReason;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Instant;
import java.util.Collection;
import java.util.HexFormat;
import java.util.List;
import java.util.Optional;

/**
 * Kho refresh token. Nhận và trả chuỗi token THẬT ở biên, nhưng chỉ ghi / tra bản băm
 * SHA-256 của nó (V74): DB hay file backup bị lộ cũng không dùng được để gia hạn phiên.
 */
@Repository
public class RefreshTokenRepository {

    private static final String SESSION_LOCK_KEY_PREFIX = "refresh_tokens:";

    private final RefreshTokenJpaRepository jpa;
    private final JdbcTemplate jdbc;

    public RefreshTokenRepository(RefreshTokenJpaRepository jpa, JdbcTemplate jdbc) {
        this.jpa = jpa;
        this.jdbc = jdbc;
    }

    /**
     * Xếp hàng các lượt mở phiên của cùng một người tới hết transaction hiện tại. Không có
     * khoá này, hai lần đăng nhập đồng thời cùng đếm thấy {@code N - 1} phiên, cùng không
     * đẩy ai ra, và tài khoản lọt lên {@code N + 1} thiết bị.
     *
     * <p>{@code MANDATORY}: khoá cấp transaction mà không có transaction bao ngoài thì
     * nhả ngay khi câu lệnh xong — gọi như thế là lỗi lập trình, phải nổ.
     */
    @Transactional(propagation = Propagation.MANDATORY)
    public void lockSessionsOf(String userId) {
        jdbc.query("SELECT pg_advisory_xact_lock(hashtextextended(?, 0))",
                resultSet -> null, SESSION_LOCK_KEY_PREFIX + userId);
    }

    /** Phiên chưa bị đá và chưa hết hạn, phiên lâu không gia hạn nhất đứng đầu. */
    @Transactional(readOnly = true)
    public List<RefreshTokenEntity> findActiveSessionsOf(String userId) {
        return jpa.findActiveSessionsOf(userId, Instant.now());
    }

    @Transactional(readOnly = true)
    public Optional<RefreshTokenEntity> findBySessionId(String sessionId) {
        return jpa.findBySessionId(sessionId);
    }

    @Transactional
    public void saveNewSession(String sessionId, String token, String userId, Instant expiresAt) {
        jpa.save(new RefreshTokenEntity(hash(token), sessionId, userId, expiresAt));
    }

    /**
     * Thay refresh token của một phiên bằng token mới, giữ nguyên mã phiên.
     *
     * @return {@code false} khi token cũ không còn (một lượt refresh song song vừa dùng
     *         nó, hoặc phiên vừa bị đá) — người gọi coi như token không hợp lệ.
     */
    @Transactional
    public boolean rotate(String oldToken, String newToken, Instant expiresAt) {
        return jpa.rotate(hash(oldToken), hash(newToken), expiresAt) == 1;
    }

    /**
     * Cấp token mới cho phiên mà máy chỉ còn giữ token liền trước: token liền trước vẫn
     * được giữ, nên nếu phản hồi lần này lại thất lạc máy vẫn còn đường thử lại.
     *
     * @return {@code false} khi phiên vừa đổi token (một lượt song song đi trước) hoặc
     *         vừa bị đá.
     */
    @Transactional
    public boolean replaceCurrentToken(RefreshTokenEntity session, String newToken, Instant expiresAt) {
        return jpa.replaceCurrentToken(session.getTokenHash(), hash(newToken), expiresAt) == 1;
    }

    /** Đá các phiên nhưng giữ dòng lại để máy bị đá còn được biết lý do. */
    @Transactional
    public void markRevoked(Collection<String> sessionIds, SessionRevocationReason reason) {
        if (sessionIds.isEmpty()) return;
        jpa.markRevoked(sessionIds, reason, Instant.now());
    }

    @Transactional(readOnly = true)
    public Optional<RefreshTokenEntity> findByToken(String token) {
        return jpa.findById(hash(token));
    }

    /** Phiên mà {@code token} là token liền trước — máy đã mất lượt xoay vòng gần nhất. */
    @Transactional(readOnly = true)
    public Optional<RefreshTokenEntity> findByPreviousToken(String token) {
        return jpa.findByPreviousTokenHash(hash(token));
    }

    @Transactional
    public void deleteByToken(String token) {
        jpa.deleteByCurrentOrPreviousTokenHash(hash(token));
    }

    /** Xoá một phiên đã nạp — dùng khi xoay vòng token hoặc đá thiết bị cũ nhất. */
    @Transactional
    public void delete(RefreshTokenEntity session) {
        jpa.deleteById(session.getTokenHash());
    }

    @Transactional
    public void deleteByUserId(String userId) {
        jpa.deleteByUserId(userId);
    }

    @Transactional
    public void deleteExpired(Instant now) {
        jpa.deleteExpired(now);
    }

    /**
     * SHA-256 dạng hex — cùng công thức với lệnh băm dữ liệu cũ trong V74. Không cần
     * salt: token là UUID ngẫu nhiên (122 bit ngẫu nhiên) nên không dò ngược bằng từ điển
     * được.
     */
    static String hash(String token) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(token.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("JVM thiếu SHA-256 — mọi JVM chuẩn đều bắt buộc có", e);
        }
    }
}
