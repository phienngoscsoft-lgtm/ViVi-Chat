package com.example.chat.auth;

import com.example.chat.user.SessionRevocationReason;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

public interface RefreshTokenJpaRepository extends JpaRepository<RefreshTokenEntity, String> {

    List<RefreshTokenEntity> findAllByUserIdOrderByCreatedAtAsc(String userId);

    /** Phiên còn dùng được của một người — cũ nhất trước, vì cũ nhất bị đẩy ra trước. */
    @Query("select r from RefreshTokenEntity r where r.userId = :userId "
            + "and r.revokedAt is null and r.expiresAt > :now order by r.createdAt asc")
    List<RefreshTokenEntity> findActiveSessionsOf(@Param("userId") String userId, @Param("now") Instant now);

    Optional<RefreshTokenEntity> findBySessionId(String sessionId);

    /**
     * Xoay vòng tại chỗ: đổi khoá chính sang token mới, giữ nguyên {@code session_id} và
     * {@code created_at}. Một câu UPDATE có điều kiện nên hai lượt refresh song song bằng
     * cùng token chỉ có một lượt đổi được dòng (lượt kia nhận 0).
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "update refresh_tokens set token_hash = :newHash, expires_at = :expiresAt "
            + "where token_hash = :oldHash and revoked_at is null", nativeQuery = true)
    int rotate(@Param("oldHash") String oldHash, @Param("newHash") String newHash,
               @Param("expiresAt") Instant expiresAt);

    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("update RefreshTokenEntity r set r.revokedAt = :at, r.revokedReason = :reason "
            + "where r.sessionId in :sessionIds and r.revokedAt is null")
    int markRevoked(@Param("sessionIds") Collection<String> sessionIds,
                    @Param("reason") SessionRevocationReason reason,
                    @Param("at") Instant at);

    void deleteByUserId(String userId);

    @Modifying
    @Query("delete from RefreshTokenEntity r where r.expiresAt < :now")
    void deleteExpired(@Param("now") Instant now);
}
