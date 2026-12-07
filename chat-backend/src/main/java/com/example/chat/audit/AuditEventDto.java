package com.example.chat.audit;

import java.time.Instant;
import java.util.List;

/** Một dòng nhật ký trả cho màn quản trị. */
public record AuditEventDto(
        long id,
        Instant occurredAt,
        AuditAction action,
        AuditOutcome outcome,
        String actorUserId,
        String actorUsername,
        String targetUserId,
        String targetLabel,
        String detail,
        String ipAddress,
        String userAgent
) {
    static AuditEventDto from(AuditEventEntity e) {
        return new AuditEventDto(e.getId(), e.getOccurredAt(), e.getAction(), e.getOutcome(),
                e.getActorUserId(), e.getActorUsername(), e.getTargetUserId(), e.getTargetLabel(),
                e.getDetail(), e.getIpAddress(), e.getUserAgent());
    }

    /** Một trang kết quả; {@code total} là tổng số dòng khớp bộ lọc. */
    public record Page(List<AuditEventDto> items, long total) {}
}
