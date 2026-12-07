package com.example.chat.chat.sticker.personal;

import com.example.chat.common.ApiException;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.util.concurrent.Semaphore;
import java.util.concurrent.TimeUnit;
import java.util.function.Supplier;

/**
 * Feature 039 — Giới hạn số ảnh sticker xử lý cùng lúc trên toàn backend (FR-017).
 *
 * <p>Giải mã + thu nhỏ + mã hoá là phần duy nhất của tính năng tốn bộ nhớ đáng kể (vài
 * MB tới ~33MB mỗi ảnh). Trên máy on-premise 2GB, heap backend chỉ ~450MB và phải chia
 * với chat, cuộc gọi — nên chặn trần số ảnh xử lý đồng thời thay vì để nhiều người tải
 * lên cùng lúc đẩy heap đi đâu thì đi.
 *
 * <p>Yêu cầu vượt mức xếp hàng (công bằng theo thứ tự tới) chứ không lỗi; chỉ khi chờ
 * quá {@code processing-wait-timeout} mới báo bận. Bản cài chạy một tiến trình backend
 * nên semaphore trong JVM là đủ.
 */
@Component
public class StickerProcessingGate {

    private final Semaphore permits;
    private final Duration waitTimeout;

    @Autowired
    public StickerProcessingGate(PersonalStickerProperties props) {
        this(props.maxConcurrentProcessing(), props.processingWaitTimeout());
    }

    StickerProcessingGate(int maxConcurrent, Duration waitTimeout) {
        this.permits = new Semaphore(maxConcurrent, true);
        this.waitTimeout = waitTimeout;
    }

    /**
     * Chạy {@code task} khi tới lượt; luôn trả lại lượt kể cả khi task ném lỗi.
     *
     * @throws ApiException 503 STICKER_PROCESSING_BUSY nếu chờ quá hạn
     */
    public <T> T runExclusive(Supplier<T> task) {
        acquireOrThrowBusy();
        try {
            return task.get();
        } finally {
            permits.release();
        }
    }

    private void acquireOrThrowBusy() {
        boolean acquired;
        try {
            acquired = permits.tryAcquire(waitTimeout.toMillis(), TimeUnit.MILLISECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            acquired = false;
        }
        if (!acquired) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "STICKER_PROCESSING_BUSY",
                    "Máy chủ đang bận xử lý ảnh, vui lòng thử lại");
        }
    }
}
