package com.example.chat.common.task;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@DisplayName("BackgroundTaskGcJob — GC bảng background_tasks (DB-03)")
class BackgroundTaskGcJobTest {

    private BackgroundTaskRepository taskRepo;
    private BackgroundTaskGcJob gcJob;

    @BeforeEach
    void setUp() {
        taskRepo = mock(BackgroundTaskRepository.class);
        gcJob = new BackgroundTaskGcJob(taskRepo, Duration.ofHours(168));
    }

    @Nested
    @DisplayName("Dọn dẹp định kỳ")
    class Cleanup {

        @Test
        @DisplayName("Chạy dọn dẹp → xoá task PROCESSED cũ và đếm DEAD_LETTER")
        void cleanup_deletesProcessedAndCountsDeadLetter() {
            // given
            when(taskRepo.deleteProcessedOlderThan(any(Instant.class))).thenReturn(5);
            when(taskRepo.countDeadLetter()).thenReturn(2L);

            // when
            gcJob.cleanup();

            // then
            verify(taskRepo, times(1)).deleteProcessedOlderThan(any(Instant.class));
            verify(taskRepo, times(1)).countDeadLetter();
        }

        @Test
        @DisplayName("Repository quăng exception → bắt lỗi, không ném ra ngoài")
        void cleanup_repositoryThrows_swallowsException() {
            // given
            doThrow(new RuntimeException("DB down"))
                    .when(taskRepo).deleteProcessedOlderThan(any(Instant.class));

            // when / then
            gcJob.cleanup();

            verify(taskRepo, times(1)).deleteProcessedOlderThan(any(Instant.class));
        }
    }
}
