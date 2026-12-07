package com.example.chat.auth.twofactor;

import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

/** Truy cập dữ liệu 2FA: cài đặt TOTP và mã dự phòng của từng người. */
@Repository
class TwoFactorRepository {

    private final UserTwoFactorJpaRepository settings;
    private final RecoveryCodeJpaRepository recoveryCodes;

    TwoFactorRepository(UserTwoFactorJpaRepository settings,
                        RecoveryCodeJpaRepository recoveryCodes) {
        this.settings = settings;
        this.recoveryCodes = recoveryCodes;
    }

    Optional<UserTwoFactorEntity> find(String userId) {
        return settings.findById(userId);
    }

    Optional<UserTwoFactorEntity> findForUpdate(String userId) {
        return settings.findForUpdate(userId);
    }

    boolean isEnabled(String userId) {
        return settings.findById(userId).map(UserTwoFactorEntity::isEnabled).orElse(false);
    }

    UserTwoFactorEntity save(UserTwoFactorEntity entity) {
        return settings.save(entity);
    }

    /** Xoá hẳn 2FA của người này: cài đặt và mọi mã dự phòng. */
    void deleteAllOf(String userId) {
        recoveryCodes.deleteAllOf(userId);
        settings.deleteById(userId);
        settings.flush();
    }

    void replaceRecoveryCodes(String userId, List<String> codeHashes) {
        recoveryCodes.deleteAllOf(userId);
        recoveryCodes.saveAll(codeHashes.stream().map(hash -> new RecoveryCodeEntity(userId, hash)).toList());
    }

    List<RecoveryCodeEntity> unusedRecoveryCodes(String userId) {
        return recoveryCodes.findUnused(userId);
    }

    void saveRecoveryCode(RecoveryCodeEntity code) {
        recoveryCodes.save(code);
    }
}
