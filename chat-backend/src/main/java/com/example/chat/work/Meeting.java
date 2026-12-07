package com.example.chat.work;

import java.time.Instant;

public record Meeting(
        String id,
        String title,
        String description,
        Instant startTime,
        Instant endTime,
        String location,
        String conversationId,
        String creatorId,
        Instant createdAt
) {}
