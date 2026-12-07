package com.example.chat.user;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Optional;
import java.util.List;

public interface UserJpaRepository extends JpaRepository<UserEntity, String> {

    @Query("select u from UserEntity u where lower(u.username) = lower(:username)")
    Optional<UserEntity> findByUsernameIgnoreCase(@Param("username") String username);

    @Query("select count(u) > 0 from UserEntity u where lower(u.username) = lower(:username)")
    boolean existsByUsernameIgnoreCase(@Param("username") String username);

    /** Gợi ý người để bắt đầu trò chuyện — bỏ tài khoản đã khoá, như truy vấn tìm kiếm. */
    @Query("""
        select u from UserEntity u
        where u.id <> :userId
          and u.deactivatedAt is null
        order by u.username asc
        """)
    List<UserEntity> findSuggestions(@Param("userId") String userId, org.springframework.data.domain.Pageable pageable);

    long countByRoleAndDeactivatedAtIsNull(UserRole role);

    /**
     * Chỉ những cột quyết định "request này có được đi tiếp không" (và nếu không thì
     * vì sao) — cố tình không nạp cả entity vì {@link AccountStatusCache} gọi nó trên
     * đường đi của mọi request.
     */
    @Query("""
        select new com.example.chat.user.AccountStatus(
            u.deactivatedAt, u.sessionsValidFrom, u.sessionsRevokedReason)
        from UserEntity u
        where u.id = :userId
        """)
    Optional<AccountStatus> findAccountStatus(@Param("userId") String userId);

    /**
     * Thu hồi mọi access token đã phát cho một người dùng bằng cách đẩy mốc
     * {@code sessions_valid_from} lên, kèm lý do để thiết bị bị đăng xuất báo đúng. Viết thẳng bằng UPDATE thay vì nạp–sửa–lưu
     * entity vì đây là thao tác một cột, và entity đang nằm trong persistence context
     * của cùng request (admin vừa đổi mật khẩu) sẽ ghi đè mất nếu lưu chồng lên nhau.
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("""
        update UserEntity u
        set u.sessionsValidFrom = :validFrom, u.sessionsRevokedReason = :reason
        where u.id = :userId
        """)
    int updateSessionsRevocation(@Param("userId") String userId,
                                 @Param("validFrom") Instant validFrom,
                                 @Param("reason") SessionRevocationReason reason);
}
