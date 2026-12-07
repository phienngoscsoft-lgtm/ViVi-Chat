package com.example.chat.auth.twofactor;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Optional;

interface UserTwoFactorJpaRepository extends JpaRepository<UserTwoFactorEntity, String> {

    /** Khoá dòng khi kiểm mã: hai lượt cùng mã chạy song song chỉ một lượt qua. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("SELECT s FROM UserTwoFactorEntity s WHERE s.userId = :userId")
    Optional<UserTwoFactorEntity> findForUpdate(@Param("userId") String userId);
}
