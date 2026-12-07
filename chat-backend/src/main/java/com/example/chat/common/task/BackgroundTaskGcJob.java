package com.example.chat.common.task;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;

/**
 * Job chạy ngầm định kỳ dọn bảng {@code background_tasks} để tránh tăng trưởng vô hạn (DB-03).
 *
 * <p>Chỉ xoá các task đã xử lý xong ({@code PROCESSED}) cũ hơn grace period — task
 * {@code DEAD_LETTER} được <b>giữ lại</b> làm bằng chứng lỗi, đồng thời phát cảnh báo (WARN)
 * để vận hành phát hiện và xử lý thủ công.
 */
@Component
public class BackgroundTaskGcJob {

    private static final Logger log = LoggerFactory.getLogger(BackgroundTaskGcJob.class);

    private final BackgroundTaskRepository taskRepo;
    private final Duration gracePeriod;

    public BackgroundTaskGcJob(
            BackgroundTaskRepository taskRepo,
            @Value("${app.background-tasks.gc.grace-period:PT168H}") Duration gracePeriod) {
        this.taskRepo = taskRepo;
        this.gracePeriod = gracePeriod;
    }

    @Scheduled(cron = "${app.background-tasks.gc.cron:0 40 3 * * *}")
    public void cleanup() {
        try {
            Instant before = Instant.now().minus(gracePeriod);
            int deleted = taskRepo.deleteProcessedOlderThan(before);
            if (deleted > 0) {
                log.info("GC background_tasks: đã xoá {} task PROCESSED cũ hơn {}", deleted, before);
            }

            long deadLetterCount = taskRepo.countDeadLetter();
            if (deadLetterCount > 0) {
                log.warn("GC background_tasks: còn {} task ở DEAD_LETTER cần xử lý thủ công", deadLetterCount);
            }
        } catch (Exception e) {
            log.error("Lỗi khi GC background_tasks: {}", e.getMessage(), e);
        }
    }
}
