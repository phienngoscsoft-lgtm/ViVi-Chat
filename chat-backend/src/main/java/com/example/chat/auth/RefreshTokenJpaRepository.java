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

    /**
     * Phiên còn dùng được của một người — phiên lâu không gia hạn nhất đứng đầu, vì nó bị
     * đẩy ra trước. {@code expires_at} được đặt lại mỗi lượt refresh nên sắp theo nó là
     * sắp theo lần dùng gần nhất.
     */
    @Query("select r from RefreshTokenEntity r where r.userId = :userId "
            + "and r.revokedAt is null and r.expiresAt > :now order by r.expiresAt asc, r.createdAt asc")
    List<RefreshTokenEntity> findActiveSessionsOf(@Param("userId") String userId, @Param("now") Instant now);

    Optional<RefreshTokenEntity> findBySessionId(String sessionId);

    Optional<RefreshTokenEntity> findByPreviousTokenHash(String previousTokenHash);

    /**
     * Xoay vòng tại chỗ: đổi khoá chính sang token mới, giữ nguyên {@code session_id} và
     * {@code created_at}; token vừa bị thay lùi xuống {@code previous_token_hash} (vế phải
     * của SET đọc giá trị CŨ của dòng). Một câu UPDATE có điều kiện nên hai lượt refresh
     * song song bằng cùng token chỉ có một lượt đổi được dòng (lượt kia nhận 0).
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "update refresh_tokens set previous_token_hash = token_hash, "
            + "token_hash = :newHash, expires_at = :expiresAt "
            + "where token_hash = :oldHash and revoked_at is null", nativeQuery = true)
    int rotate(@Param("oldHash") String oldHash, @Param("newHash") String newHash,
               @Param("expiresAt") Instant expiresAt);

    /**
     * Thay token hiện tại mà KHÔNG lùi nó xuống {@code previous_token_hash} — dùng khi máy
     * gửi token liền trước: token hiện tại chưa từng về tới máy nên không cần nhớ. Điều
     * kiện trên token hiện tại để hai lượt song song chỉ một lượt thắng, như {@link #rotate}.
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "update refresh_tokens set token_hash = :newHash, expires_at = :expiresAt "
            + "where token_hash = :currentHash and revoked_at is null", nativeQuery = true)
    int replaceCurrentToken(@Param("currentHash") String currentHash, @Param("newHash") String newHash,
                            @Param("expiresAt") Instant expiresAt);

    /** Đăng xuất bằng token hiện tại hay token liền trước đều đóng đúng phiên đó. */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("delete from RefreshTokenEntity r where r.tokenHash = :hash or r.previousTokenHash = :hash")
    int deleteByCurrentOrPreviousTokenHash(@Param("hash") String hash);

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
