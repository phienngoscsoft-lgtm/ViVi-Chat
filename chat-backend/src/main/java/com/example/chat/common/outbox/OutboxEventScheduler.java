package com.example.chat.common.outbox;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.data.domain.PageRequest;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import java.time.Instant;
import java.util.List;
import java.util.concurrent.Executor;

@Component
public class OutboxEventScheduler {

    private static final Logger log = LoggerFactory.getLogger(OutboxEventScheduler.class);

    /** Chỉ thử lại tối đa số lần này trước khi chuyển event sang DEAD_LETTER. */
    private static final int MAX_RETRIES = 5;

    private final OutboxEventRepository outboxEventRepo;
    private final OutboxService outboxService;
    private final Executor outboxDispatchExecutor;

    public OutboxEventScheduler(OutboxEventRepository outboxEventRepo,
                                OutboxService outboxService,
                                @Qualifier(OutboxAsyncConfig.EXECUTOR_BEAN) Executor outboxDispatchExecutor) {
        this.outboxEventRepo = outboxEventRepo;
        this.outboxService = outboxService;
        this.outboxDispatchExecutor = outboxDispatchExecutor;
    }

    /**
     * Quét và xử lý lại các event chưa gửi thành công (PENDING hoặc FAILED).
     * Chạy mỗi fixedDelayMs được cấu hình.
     *
     * <p><b>RT-02:</b> Không tự gọi {@code processEvent} trên thread scheduler — làm vậy
     * sẽ chạy song song với đường dispatch tức thì và có thể publish sai thứ tự. Thay vào
     * đó đẩy việc vào <b>đúng</b> executor đơn luồng {@link OutboxAsyncConfig#EXECUTOR_BEAN}:
     * mọi đường dispatch (tức thì lẫn phục hồi) dùng chung một làn FIFO nên không bao giờ
     * có hai {@code processEvent} chạy đồng thời. Submit lại một event đã xử lý là idempotent
     * vì {@code processEvent} bắt đầu bằng {@code claim()} và bỏ qua nếu event không còn xử lý được.
     */
    @Scheduled(fixedDelayString = "${app.outbox.scheduler.fixed-delay-ms:5000}")
    public void processPendingEvents() {
        // Lấy danh sách tối đa 20 events để tránh nghẽn bộ nhớ; bao gồm cả event
        // PROCESSING đã treo quá lâu (worker chết giữa lúc publish) để không mất tin.
        Instant staleBefore = Instant.now().minus(OutboxEventStore.PROCESSING_STALE_AFTER);
        List<OutboxEventEntity> pending = outboxEventRepo.findProcessableEvents(staleBefore, PageRequest.of(0, 20));
        if (pending.isEmpty()) {
            return;
        }

        log.info("Outbox scheduler: found {} pending events to process", pending.size());

        for (OutboxEventEntity event : pending) {
            // Event lỗi không phục hồi được (ví dụ payload sai định dạng) → dừng thử lại.
            if (event.getRetryCount() >= MAX_RETRIES) {
                event.setStatus("DEAD_LETTER");
                outboxEventRepo.save(event);
                log.error("Outbox event {} reached max retries. Moved to DEAD_LETTER", event.getId());
                continue;
            }

            // Giữ nguyên thứ tự created_at ASC của findProcessableEvents khi đưa vào làn dispatch.
            String eventId = event.getId();
            outboxDispatchExecutor.execute(() -> {
                try {
                    outboxService.processEvent(eventId);
                } catch (Exception e) {
                    log.error("Error processing outbox event id={} in scheduler: {}", eventId, e.getMessage());
                }
            });
        }
    }
}
