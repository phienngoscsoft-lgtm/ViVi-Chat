package com.example.chat.common.outbox;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.Instant;

/**
 * Tầng truy cập dữ liệu cho outbox, gói mọi thao tác trong <b>transaction ngắn</b>.
 *
 * <p>Tách khỏi {@link OutboxService} để đường dispatch có thể gọi mạng (Centrifugo, FCM)
 * <b>ngoài</b> transaction: {@code claim} nhả connection + row-lock ngay sau khi đổi
 * trạng thái, publish xong mới {@code markProcessed}/{@code markFailed} bằng một
 * transaction ngắn khác. Nhờ vậy một DB connection không còn bị giữ suốt lời gọi mạng
 * (~publish + FCM) như trước — chống cạn connection pool dưới tải (RT-03).
 */
@Service
public class OutboxEventStore {

    /**
     * Một event ở {@code PROCESSING} lâu hơn ngưỡng này được coi là "treo" (worker chết
     * giữa lúc gọi mạng) và cho phép worker khác tiếp quản. Phải lớn hơn tổng thời gian
     * publish + đẩy push của một event để không tiếp quản nhầm event đang xử lý.
     */
    static final Duration PROCESSING_STALE_AFTER = Duration.ofSeconds(60);

    private final OutboxEventRepository outboxEventRepo;

    public OutboxEventStore(OutboxEventRepository outboxEventRepo) {
        this.outboxEventRepo = outboxEventRepo;
    }

    /**
     * Ghi event mới. Chạy trong transaction của caller (RoomService/MessageService…) để
     * event nằm cùng một commit với dữ liệu nghiệp vụ — nền tảng của outbox pattern.
     */
    @Transactional
    public void insert(OutboxEventEntity event) {
        outboxEventRepo.save(event);
    }

    /**
     * Giành quyền xử lý một event bằng transaction NGẮN (chỉ đọc + đổi trạng thái sang
     * {@code PROCESSING}, KHÔNG gọi mạng) rồi commit ngay để nhả connection + row-lock.
     *
     * @return event (đã detach) nếu giành được; {@code null} nếu không có gì để làm
     *         (không tồn tại / đã {@code PROCESSED}) hoặc worker khác đang xử lý dở.
     */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public OutboxEventEntity claim(String eventId) {
        OutboxEventEntity event = outboxEventRepo.findByIdForUpdateSkipLocked(eventId).orElse(null);
        if (event == null || "PROCESSED".equals(event.getStatus())) {
            return null;
        }
        // Đang PROCESSING và còn "tươi" → một worker khác đang gọi mạng cho event này;
        // bỏ qua để không publish/push trùng. Chỉ tiếp quản khi đã treo quá ngưỡng.
        if ("PROCESSING".equals(event.getStatus()) && !isStale(event)) {
            return null;
        }
        event.setStatus("PROCESSING");
        event.setLastAttempt(Instant.now());
        event.setRetryCount(event.getRetryCount() + 1);
        return outboxEventRepo.save(event);
    }

    /** Đánh dấu publish thành công. Transaction ngắn, chạy sau khi đã gọi mạng xong. */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markProcessed(String eventId) {
        outboxEventRepo.findById(eventId).ifPresent(event -> {
            event.setStatus("PROCESSED");
            event.setErrorMessage(null);
            outboxEventRepo.save(event);
        });
    }

    /** Đánh dấu publish thất bại để scheduler thử lại. Transaction ngắn. */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markFailed(String eventId, String errorMessage) {
        outboxEventRepo.findById(eventId).ifPresent(event -> {
            event.setStatus("FAILED");
            event.setErrorMessage(errorMessage);
            outboxEventRepo.save(event);
        });
    }

    private static boolean isStale(OutboxEventEntity event) {
        Instant lastAttempt = event.getLastAttempt();
        return lastAttempt == null || lastAttempt.isBefore(Instant.now().minus(PROCESSING_STALE_AFTER));
    }
}
