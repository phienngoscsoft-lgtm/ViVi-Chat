package com.example.chat.auth.twofactor;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

interface RecoveryCodeJpaRepository extends JpaRepository<RecoveryCodeEntity, Long> {

    @Query("SELECT c FROM RecoveryCodeEntity c WHERE c.userId = :userId AND c.usedAt IS NULL")
    List<RecoveryCodeEntity> findUnused(@Param("userId") String userId);

    @Modifying
    @Query("DELETE FROM RecoveryCodeEntity c WHERE c.userId = :userId")
    void deleteAllOf(@Param("userId") String userId);
}
