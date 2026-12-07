package com.example.chat.audit;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/** Truy cập bảng {@code audit_events}: chỉ thêm, đọc theo bộ lọc, và dọn theo hạn giữ. */
@Repository
public class AuditEventRepository {

    private final AuditEventJpaRepository jpa;

    public AuditEventRepository(AuditEventJpaRepository jpa) {
        this.jpa = jpa;
    }

    public void append(AuditEventEntity event) {
        jpa.save(event);
    }

    /** Mới nhất trước. Tham số null = không lọc theo tiêu chí đó. */
    public Page<AuditEventEntity> search(AuditSearchCriteria criteria, int offset, int limit) {
        Specification<AuditEventEntity> spec = Specification
                .where(equalTo("action", criteria.action()))
                .and(equalTo("actorUserId", criteria.actorUserId()))
                .and(equalTo("targetUserId", criteria.targetUserId()))
                .and(occurredAtOrAfter(criteria.from()))
                .and(occurredBefore(criteria.to()));
        var page = PageRequest.of(offset / limit, limit,
                Sort.by(Sort.Order.desc("occurredAt"), Sort.Order.desc("id")));
        return jpa.findAll(spec, page);
    }

    @Transactional
    public int deleteOlderThan(Instant cutoff) {
        return jpa.deleteOlderThan(cutoff);
    }

    private static Specification<AuditEventEntity> equalTo(String field, Object value) {
        return value == null ? null : (root, query, cb) -> cb.equal(root.get(field), value);
    }

    private static Specification<AuditEventEntity> occurredAtOrAfter(Instant from) {
        return from == null ? null : (root, query, cb) -> cb.greaterThanOrEqualTo(root.get("occurredAt"), from);
    }

    private static Specification<AuditEventEntity> occurredBefore(Instant to) {
        return to == null ? null : (root, query, cb) -> cb.lessThan(root.get("occurredAt"), to);
    }
}
