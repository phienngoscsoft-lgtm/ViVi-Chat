package com.example.chat.auth;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Instant;

/**
 * Job chạy ngầm định kỳ quét và dọn dẹp các Refresh Token hết hạn khỏi database.
 */
@Component
public class RefreshTokenGcJob {

    private static final Logger log = LoggerFactory.getLogger(RefreshTokenGcJob.class);

    private final RefreshTokenRepository refreshTokenRepository;
    private final LoginSessionStatusCache loginSessionStatusCache;

    public RefreshTokenGcJob(RefreshTokenRepository refreshTokenRepository,
                             LoginSessionStatusCache loginSessionStatusCache) {
        this.refreshTokenRepository = refreshTokenRepository;
        this.loginSessionStatusCache = loginSessionStatusCache;
    }

    /**
     * Dọn dẹp các refresh token đã hết hạn.
     */
    @Scheduled(cron = "${app.refresh-token.gc.cron:0 0 0 * * *}")
    public void cleanup() {
        log.info("Bắt đầu dọn dẹp Refresh Token hết hạn...");
        try {
            Instant now = Instant.now();
            refreshTokenRepository.deleteExpired(now);
            loginSessionStatusCache.purgeExpired();
            log.info("Đã hoàn thành dọn dẹp các Refresh Token hết hạn tại thời điểm {}", now);
        } catch (Exception e) {
            log.error("Lỗi khi dọn dẹp Refresh Token hết hạn: {}", e.getMessage(), e);
        }
    }
}
