package com.example.chat.appupdate;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface AppReleaseJpaRepository extends JpaRepository<AppReleaseEntity, String> {

    /** Bản mới nhất của một nền tảng = version_code lớn nhất. */
    Optional<AppReleaseEntity> findFirstByPlatformOrderByVersionCodeDesc(String platform);

    boolean existsByPlatformAndVersionCode(String platform, int versionCode);
}
