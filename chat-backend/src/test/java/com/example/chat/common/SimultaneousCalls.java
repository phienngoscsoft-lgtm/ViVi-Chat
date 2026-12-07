package com.example.chat.common;

import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;

/**
 * Chạy nhiều tác vụ CÙNG LÚC từ một vạch xuất phát chung, để chúng va nhau thật
 * trong DB thay vì bị tuần tự hoá bởi thứ tự submit.
 *
 * <p>Dùng cho test hồi quy lỗi tranh chấp (tạo trùng, bỏ phiếu trùng…). Kết quả
 * của từng tác vụ được giữ nguyên — cả giá trị lẫn exception — để mỗi test tự
 * quyết định thế nào là đúng, thay vì helper nuốt lỗi.
 */
public final class SimultaneousCalls {

    private static final Duration FINISH_TIMEOUT = Duration.ofSeconds(20);

    private SimultaneousCalls() {}

    /** Kết cục của một tác vụ: có giá trị nếu thành công, có {@code error} nếu ném lỗi. */
    public record Outcome<T>(T value, Throwable error) {
        public boolean succeeded() {
            return error == null;
        }
    }

    @SafeVarargs
    public static <T> List<Outcome<T>> run(Callable<T>... tasks) {
        ExecutorService pool = Executors.newFixedThreadPool(tasks.length);
        CountDownLatch startLine = new CountDownLatch(1);
        try {
            List<Future<T>> futures = new ArrayList<>();
            for (Callable<T> task : tasks) {
                futures.add(pool.submit(() -> {
                    startLine.await();
                    return task.call();
                }));
            }
            startLine.countDown();

            List<Outcome<T>> outcomes = new ArrayList<>();
            for (Future<T> future : futures) {
                outcomes.add(awaitOutcome(future));
            }
            return outcomes;
        } finally {
            pool.shutdownNow();
        }
    }

    private static <T> Outcome<T> awaitOutcome(Future<T> future) {
        try {
            return new Outcome<>(future.get(FINISH_TIMEOUT.toSeconds(), TimeUnit.SECONDS), null);
        } catch (ExecutionException e) {
            return new Outcome<>(null, e.getCause());
        } catch (InterruptedException | TimeoutException e) {
            throw new IllegalStateException("Tác vụ không kết thúc trong " + FINISH_TIMEOUT, e);
        }
    }
}
