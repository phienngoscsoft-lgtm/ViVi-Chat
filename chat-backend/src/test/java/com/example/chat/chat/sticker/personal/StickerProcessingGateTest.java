package com.example.chat.chat.sticker.personal;

import com.example.chat.common.ApiException;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DisplayName("StickerProcessingGate — tối đa N ảnh xử lý cùng lúc (FR-017)")
class StickerProcessingGateTest {

    private final ExecutorService pool = Executors.newFixedThreadPool(4);

    @AfterEach
    void tearDown() {
        pool.shutdownNow();
    }

    @Test
    @DisplayName("Trần 2: hai tác vụ chạy song song, tác vụ thứ 3 CHỜ rồi chạy khi có chỗ — không lỗi")
    void shouldQueueThirdTask_untilAPermitIsReleased() throws Exception {
        // given — hai tác vụ giữ chỗ tới khi được thả
        var gate = new StickerProcessingGate(2, Duration.ofSeconds(5));
        var release = new CountDownLatch(1);
        var bothStarted = new CountDownLatch(2);
        var maxConcurrent = new AtomicInteger();
        var running = new AtomicInteger();
        Runnable holdingTask = () -> gate.runExclusive(() -> {
            maxConcurrent.accumulateAndGet(running.incrementAndGet(), Math::max);
            bothStarted.countDown();
            await(release);
            running.decrementAndGet();
            return null;
        });
        pool.submit(holdingTask);
        pool.submit(holdingTask);
        assertThat(bothStarted.await(2, TimeUnit.SECONDS)).isTrue();

        // when — tác vụ thứ 3 tới khi đã đủ 2
        Future<String> third = pool.submit(() -> gate.runExclusive(() -> "xong"));
        Thread.sleep(200);
        assertThat(third.isDone()).as("tác vụ thứ 3 phải đang chờ").isFalse();
        release.countDown();

        // then
        assertThat(third.get(2, TimeUnit.SECONDS)).isEqualTo("xong");
        assertThat(maxConcurrent.get()).as("không bao giờ quá 2 tác vụ cùng lúc").isEqualTo(2);
    }

    @Test
    @DisplayName("Chờ quá hạn → 503 STICKER_PROCESSING_BUSY")
    void shouldThrowBusy_whenWaitExceedsTimeout() throws Exception {
        var gate = new StickerProcessingGate(1, Duration.ofMillis(100));
        var release = new CountDownLatch(1);
        var started = new CountDownLatch(1);
        pool.submit(() -> gate.runExclusive(() -> {
            started.countDown();
            await(release);
            return null;
        }));
        assertThat(started.await(2, TimeUnit.SECONDS)).isTrue();

        try {
            assertThatThrownBy(() -> gate.runExclusive(() -> "không tới lượt"))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("STICKER_PROCESSING_BUSY");
        } finally {
            release.countDown();
        }
    }

    @Test
    @DisplayName("Tác vụ ném lỗi → vẫn trả lại chỗ cho tác vụ sau")
    void shouldReleasePermit_whenTaskThrows() {
        var gate = new StickerProcessingGate(1, Duration.ofMillis(100));

        assertThatThrownBy(() -> gate.runExclusive(() -> {
            throw new IllegalStateException("ảnh hỏng");
        })).isInstanceOf(IllegalStateException.class);

        assertThat(gate.runExclusive(() -> "vẫn chạy được")).isEqualTo("vẫn chạy được");
    }

    private static void await(CountDownLatch latch) {
        try {
            latch.await(5, TimeUnit.SECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
