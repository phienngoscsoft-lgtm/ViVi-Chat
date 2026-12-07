package com.example.chat.common.outbox;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

@Component
public class OutboxEventListener {

    private static final Logger log = LoggerFactory.getLogger(OutboxEventListener.class);

    private final OutboxService outboxService;

    public OutboxEventListener(OutboxService outboxService) {
        this.outboxService = outboxService;
    }

    /**
     * Chỉ xử lý sự kiện SAU KHI database transaction đã commit thành công.
     * Dùng @Async để xử lý bất đồng bộ, tránh block main thread/request thread.
     *
     * Chạy trên executor đơn luồng {@link OutboxAsyncConfig#EXECUTOR_BEAN} để publish
     * tuần tự theo đúng thứ tự commit (RT-02) — không dùng pool @Async mặc định đa luồng.
     */
    @Async(OutboxAsyncConfig.EXECUTOR_BEAN)
    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
    public void handleOutboxEventCreated(OutboxEventCreatedEvent event) {
        log.debug("TransactionalEventListener picked up outbox event: {}", event.eventId());
        try {
            outboxService.processEvent(event.eventId());
        } catch (Exception e) {
            log.error("Error processing outbox event {} immediately after commit", event.eventId(), e);
        }
    }
}
