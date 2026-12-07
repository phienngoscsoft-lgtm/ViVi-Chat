package com.example.chat.license;

import com.example.chat.user.UserJpaRepository;
import org.springframework.stereotype.Service;

import java.time.Instant;

/** Dựng trạng thái bản quyền cho client từ kết quả kiểm tra gần nhất. */
@Service
public class LicenseStatusService {

    private final LicenseCheckerService licenseChecker;
    private final UserJpaRepository userRepository;

    public LicenseStatusService(LicenseCheckerService licenseChecker, UserJpaRepository userRepository) {
        this.licenseChecker = licenseChecker;
        this.userRepository = userRepository;
    }

    public LicenseStatusResponse currentStatus() {
        return licenseChecker.currentSnapshot()
                .map(this::toResponse)
                .orElseGet(LicenseStatusResponse::notEnforced);
    }

    private LicenseStatusResponse toResponse(LicenseSnapshot snapshot) {
        Instant now = Instant.now();
        return new LicenseStatusResponse(
                true,
                snapshot.status(),
                snapshot.customerName(),
                snapshot.expiresAt(),
                snapshot.graceEndsAt(),
                LicenseCheckerService.daysUntil(now, snapshot.expiresAt()),
                LicenseCheckerService.daysUntil(now, snapshot.graceEndsAt()),
                snapshot.maxUsers(),
                userRepository.count());
    }
}
