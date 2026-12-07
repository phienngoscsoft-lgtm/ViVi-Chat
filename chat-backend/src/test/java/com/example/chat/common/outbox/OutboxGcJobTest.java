package com.example.chat.common.outbox;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Duration;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

@DisplayName("OutboxGcJob — GC bảng outbox_events (DB-03)")
class OutboxGcJobTest {

    private static final Duration PAYLOAD_SCRUB_AFTER = Duration.ofMinutes(10);

    private OutboxEventRepository outboxEventRepo;
    private OutboxGcJob gcJob;

    @BeforeEach
    void setUp() {
        outboxEventRepo = mock(OutboxEventRepository.class);
        // grace-period 7 ngày, xoá payload sau 10 phút — như mặc định production
        gcJob = new OutboxGcJob(outboxEventRepo, Duration.ofHours(168), PAYLOAD_SCRUB_AFTER);
    }

    @Nested
    @DisplayName("Dọn dẹp định kỳ")
    class Cleanup {

        @Test
        @DisplayName("Chạy dọn dẹp → xoá event PROCESSED cũ và đếm DEAD_LETTER")
        void cleanup_deletesProcessedAndCountsDeadLetter() {
            // given
            when(outboxEventRepo.deleteProcessedOlderThan(any(Instant.class))).thenReturn(3);
            when(outboxEventRepo.countDeadLetter()).thenReturn(0L);

            // when
            gcJob.cleanup();

            // then
            verify(outboxEventRepo, times(1)).deleteProcessedOlderThan(any(Instant.class));
            verify(outboxEventRepo, times(1)).countDeadLetter();
        }

        @Test
        @DisplayName("Repository quăng exception → bắt lỗi, không ném ra ngoài (không chặn scheduler)")
        void cleanup_repositoryThrows_swallowsException() {
            // given
            doThrow(new RuntimeException("DB down"))
                    .when(outboxEventRepo).deleteProcessedOlderThan(any(Instant.class));

            // when / then — không được ném exception
            gcJob.cleanup();

            verify(outboxEventRepo, times(1)).deleteProcessedOlderThan(any(Instant.class));
        }
    }

    @Nested
    @DisplayName("Xoá payload event đã phát (rà soát DB 2026-09-26)")
    class ScrubPayloads {

        @Test
        @DisplayName("Chạy xoá payload → chỉ nhắm event PROCESSED cũ hơn 10 phút, thay bằng '{}'")
        void scrub_targetsProcessedOlderThanScrubAfter() {
            // given
            Instant startedAt = Instant.now();

            // when
            gcJob.scrubProcessedPayloads();

            // then
            var before = ArgumentCaptor.forClass(Instant.class);
            verify(outboxEventRepo).scrubPayloadsProcessedBefore(before.capture(), eq("{}"));
            assertThat(before.getValue())
                    .as("mốc = lúc chạy trừ 10 phút")
                    .isBetween(startedAt.minus(PAYLOAD_SCRUB_AFTER), Instant.now().minus(PAYLOAD_SCRUB_AFTER));
        }

        @Test
        @DisplayName("Repository quăng exception → bắt lỗi, không ném ra ngoài (không chặn scheduler)")
        void scrub_repositoryThrows_swallowsException() {
            doThrow(new RuntimeException("DB down"))
                    .when(outboxEventRepo).scrubPayloadsProcessedBefore(any(Instant.class), any());

            gcJob.scrubProcessedPayloads();

            verify(outboxEventRepo, times(1)).scrubPayloadsProcessedBefore(any(Instant.class), any());
        }
    }
}
