package com.example.chat.auth;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Instant;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class RefreshTokenGcJobTest {

    private RefreshTokenRepository refreshTokenRepository;
    private LoginSessionStatusCache loginSessionStatusCache;
    private RefreshTokenGcJob gcJob;

    @BeforeEach
    void setUp() {
        refreshTokenRepository = mock(RefreshTokenRepository.class);
        loginSessionStatusCache = mock(LoginSessionStatusCache.class);
        gcJob = new RefreshTokenGcJob(refreshTokenRepository, loginSessionStatusCache);
    }

    @Test
    @DisplayName("Chạy dọn dẹp -> gọi repo deleteExpired với thời gian hiện tại")
    void cleanup_callsRepositoryDeleteExpired() {
        gcJob.cleanup();
        verify(refreshTokenRepository, times(1)).deleteExpired(any(Instant.class));
    }

    @Test
    @DisplayName("Chạy dọn dẹp -> dọn luôn bản ghi quá hạn trong cache trạng thái phiên")
    void cleanup_purgesExpiredSessionStatuses() {
        gcJob.cleanup();
        verify(loginSessionStatusCache, times(1)).purgeExpired();
    }

    @Test
    @DisplayName("Repository quăng exception -> bắt lỗi và log, không quăng exception ra ngoài")
    void repositoryThrowsException_catchesAndLogs() {
        doThrow(new RuntimeException("Database error"))
                .when(refreshTokenRepository).deleteExpired(any(Instant.class));

        // Không được quăng exception
        gcJob.cleanup();

        verify(refreshTokenRepository, times(1)).deleteExpired(any(Instant.class));
    }
}
