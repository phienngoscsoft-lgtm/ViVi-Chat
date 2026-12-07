package com.example.chat.notification;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@DisplayName("DeviceTokenGcJob — GC bảng device_tokens (DB-03)")
class DeviceTokenGcJobTest {

    private DeviceTokenRepository deviceTokenRepository;
    private DeviceTokenGcJob gcJob;

    @BeforeEach
    void setUp() {
        deviceTokenRepository = mock(DeviceTokenRepository.class);
        // grace-period 90 ngày như mặc định production
        gcJob = new DeviceTokenGcJob(deviceTokenRepository, Duration.ofDays(90));
    }

    @Nested
    @DisplayName("Dọn dẹp định kỳ")
    class Cleanup {

        @Test
        @DisplayName("Chạy dọn dẹp → xoá token nguội theo last_seen_at")
        void cleanup_deletesStaleTokens() {
            // given
            when(deviceTokenRepository.deleteStaleOlderThan(any(Instant.class))).thenReturn(4);

            // when
            gcJob.cleanup();

            // then
            verify(deviceTokenRepository, times(1)).deleteStaleOlderThan(any(Instant.class));
        }

        @Test
        @DisplayName("Repository quăng exception → bắt lỗi, không ném ra ngoài")
        void cleanup_repositoryThrows_swallowsException() {
            // given
            doThrow(new RuntimeException("DB down"))
                    .when(deviceTokenRepository).deleteStaleOlderThan(any(Instant.class));

            // when / then
            gcJob.cleanup();

            verify(deviceTokenRepository, times(1)).deleteStaleOlderThan(any(Instant.class));
        }
    }
}
