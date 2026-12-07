package com.example.chat.work;

import java.time.Instant;

public record Task(
        String id,
        String title,
        String description,
        Instant dueDate,
        String status,
        String conversationId,
        String assigneeId,
        String creatorId,
        Instant createdAt,
        Instant completedAt
) {}
