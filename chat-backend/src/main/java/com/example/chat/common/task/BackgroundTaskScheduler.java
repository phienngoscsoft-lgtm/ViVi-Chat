package com.example.chat.common.task;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.PageRequest;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import java.util.List;

@Component
public class BackgroundTaskScheduler {

    private static final Logger log = LoggerFactory.getLogger(BackgroundTaskScheduler.class);

    private final BackgroundTaskRepository taskRepo;
    private final BackgroundTaskService taskService;

    public BackgroundTaskScheduler(BackgroundTaskRepository taskRepo, BackgroundTaskService taskService) {
        this.taskRepo = taskRepo;
        this.taskService = taskService;
    }

    /**
     * Định kỳ quét các tác vụ chưa được xử lý hoặc bị lỗi để chạy lại.
     */
    @Scheduled(fixedDelayString = "${app.background-tasks.scheduler.fixed-delay-ms:5000}")
    public void processPendingTasks() {
        List<BackgroundTaskEntity> pending = taskRepo.findPendingTasks(PageRequest.of(0, 20));
        if (pending.isEmpty()) {
            return;
        }

        log.info("Background task scheduler: found {} pending/failed tasks to process", pending.size());

        for (BackgroundTaskEntity task : pending) {
            if (task.getRetryCount() >= task.getMaxRetries()) {
                task.setStatus("DEAD_LETTER");
                taskRepo.save(task);
                log.error("Background task {} reached max retries. Moved to DEAD_LETTER", task.getId());
                continue;
            }

            try {
                taskService.processTask(task.getId());
            } catch (Exception e) {
                log.error("Error processing background task id={} in scheduler: {}", task.getId(), e.getMessage());
            }
        }
    }
}
