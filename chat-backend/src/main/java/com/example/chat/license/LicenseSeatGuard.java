package com.example.chat.license;

import com.example.chat.common.ApiException;
import com.example.chat.user.UserJpaRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.util.Optional;

/**
 * Thực thi hạn mức số người dùng ({@code maxUsers}) ghi trong license.
 *
 * <p>Chỉ chặn việc TẠO tài khoản mới. Nếu số tài khoản hiện có đã vượt hạn mức
 * (ví dụ khách gia hạn xuống gói nhỏ hơn), những người đang dùng vẫn đăng nhập
 * bình thường — khoá cả hệ thống vì lý do thương mại là hình phạt sai đối tượng.
 */
@Service
public class LicenseSeatGuard {

    private static final Logger log = LoggerFactory.getLogger(LicenseSeatGuard.class);

    public static final String LIMIT_REACHED_CODE = "LICENSE_USER_LIMIT_REACHED";

    private final LicenseCheckerService licenseChecker;
    private final UserJpaRepository userRepository;

    public LicenseSeatGuard(LicenseCheckerService licenseChecker, UserJpaRepository userRepository) {
        this.licenseChecker = licenseChecker;
        this.userRepository = userRepository;
    }

    /**
     * @throws ApiException 403 {@code LICENSE_USER_LIMIT_REACHED} khi đã dùng hết hạn mức
     */
    public void ensureSeatAvailable() {
        Optional<Integer> userLimit = licenseChecker.currentUserLimit();
        if (userLimit.isEmpty()) {
            return;
        }

        long currentUserCount = userRepository.count();
        if (currentUserCount < userLimit.get()) {
            return;
        }

        log.warn("[LICENSE] Từ chối tạo tài khoản mới — đã dùng {}/{} hạn mức người dùng.",
                currentUserCount, userLimit.get());
        throw ApiException.forbidden(LIMIT_REACHED_CODE, String.format(
                "License hiện tại chỉ cho phép %d người dùng và đã dùng hết. "
                        + "Liên hệ nhà cung cấp để nâng hạn mức.", userLimit.get()));
    }
}
