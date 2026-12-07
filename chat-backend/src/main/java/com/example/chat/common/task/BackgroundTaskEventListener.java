package com.example.chat.common.task;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

@Component
public class BackgroundTaskEventListener {

    private static final Logger log = LoggerFactory.getLogger(BackgroundTaskEventListener.class);

    private final BackgroundTaskService taskService;

    public BackgroundTaskEventListener(BackgroundTaskService taskService) {
        this.taskService = taskService;
    }

    /**
     * Chỉ xử lý sự kiện SAU KHI database transaction đã commit thành công.
     * Dùng @Async để xử lý bất đồng bộ, tránh block main thread/request thread.
     */
    @Async
    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
    public void handleBackgroundTaskCreated(BackgroundTaskCreatedEvent event) {
        log.debug("TransactionalEventListener picked up background task: {}", event.taskId());
        try {
            taskService.processTask(event.taskId());
        } catch (Exception e) {
            log.error("Error processing background task {} immediately after commit", event.taskId(), e);
        }
    }
}
