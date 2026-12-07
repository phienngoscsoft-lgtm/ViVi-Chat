package com.example.chat.audit;

import java.time.Instant;

/** Bộ lọc nhật ký; mọi trường có thể null (= không lọc). {@code to} là mốc loại trừ. */
public record AuditSearchCriteria(
        AuditAction action,
        String actorUserId,
        String targetUserId,
        Instant from,
        Instant to
) {}
