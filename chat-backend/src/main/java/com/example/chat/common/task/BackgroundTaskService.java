package com.example.chat.common.task;

import com.example.chat.common.UlidCreator;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

@Service
public class BackgroundTaskService {

    private static final Logger log = LoggerFactory.getLogger(BackgroundTaskService.class);
    private static final int DEFAULT_MAX_RETRIES = 3;

    private final BackgroundTaskRepository taskRepo;
    private final ObjectMapper objectMapper;
    private final ApplicationEventPublisher eventPublisher;
    private final Map<String, BackgroundTaskRunner> runners;

    public BackgroundTaskService(BackgroundTaskRepository taskRepo,
                                 ObjectMapper objectMapper,
                                 ApplicationEventPublisher eventPublisher,
                                 List<BackgroundTaskRunner> runnerList) {
        this.taskRepo = taskRepo;
        this.objectMapper = objectMapper;
        this.eventPublisher = eventPublisher;
        this.runners = runnerList.stream()
                .collect(Collectors.toMap(BackgroundTaskRunner::getTaskType, r -> r));
        log.info("Registered background task runners for types: {}", runners.keySet());
    }

    /**
     * Ghi tác vụ vào background_tasks table. Chạy trong transaction hiện tại.
     */
    @Transactional
    public void enqueue(String taskType, Object payload) {
        enqueue(taskType, payload, DEFAULT_MAX_RETRIES);
    }

    /**
     * Ghi tác vụ vào background_tasks table với số lần retry tối đa tùy chọn.
     */
    @Transactional
    public void enqueue(String taskType, Object payload, int maxRetries) {
        try {
            String jsonPayload = objectMapper.writeValueAsString(payload);
            String id = "task_" + UlidCreator.nextUlid();
            BackgroundTaskEntity task = new BackgroundTaskEntity(id, taskType, jsonPayload, maxRetries, Instant.now());
            taskRepo.save(task);
            log.debug("Saved background task: id={}, type={}", id, taskType);

            // Publish Spring event để xử lý sau khi transaction commit thành công
            eventPublisher.publishEvent(new BackgroundTaskCreatedEvent(id));
        } catch (JsonProcessingException e) {
            log.error("Failed to serialize task payload for type={}", taskType, e);
            throw new IllegalArgumentException("Failed to serialize task payload", e);
        }
    }

    /**
     * Thực thi tác vụ. Chạy trong transaction riêng biệt để cập nhật trạng thái độc lập.
     */
    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void processTask(String taskId) {
        BackgroundTaskEntity task = taskRepo.findByIdForUpdateSkipLocked(taskId).orElse(null);
        if (task == null || "PROCESSED".equals(task.getStatus()) || "RUNNING".equals(task.getStatus())) {
            return;
        }

        task.setStatus("RUNNING");
        task.setLastAttempt(Instant.now());
        task.setRetryCount(task.getRetryCount() + 1);
        taskRepo.saveAndFlush(task);

        try {
            BackgroundTaskRunner runner = runners.get(task.getTaskType());
            if (runner == null) {
                throw new IllegalStateException("No background task runner found for type: " + task.getTaskType());
            }

            runner.run(task.getPayload());

            task.setStatus("PROCESSED");
            task.setErrorMessage(null);
            taskRepo.save(task);
            log.info("Background task processed successfully: id={}, type={}", taskId, task.getTaskType());
        } catch (Exception e) {
            log.error("Failed to process background task id={}, type={}: {}", taskId, task.getTaskType(), e.getMessage(), e);
            if (task.getRetryCount() >= task.getMaxRetries()) {
                task.setStatus("DEAD_LETTER");
            } else {
                task.setStatus("FAILED");
            }
            task.setErrorMessage(e.getMessage());
            taskRepo.save(task);
        }
    }
}
