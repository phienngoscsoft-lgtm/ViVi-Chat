package com.example.chat.audit;

import com.example.chat.user.AdminAccessGuard;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.StringJoiner;

/** Đọc nhật ký kiểm toán cho admin (FR-005, FR-006 của 042). */
@Service
public class AuditQueryService {

    static final int DEFAULT_LIMIT = 50;
    static final int MAX_LIMIT = 200;

    private final AuditEventRepository events;
    private final AdminAccessGuard adminAccessGuard;
    private final AuditRecorder auditRecorder;

    public AuditQueryService(AuditEventRepository events, AdminAccessGuard adminAccessGuard,
                             AuditRecorder auditRecorder) {
        this.events = events;
        this.adminAccessGuard = adminAccessGuard;
        this.auditRecorder = auditRecorder;
    }

    /**
     * Mỗi lần truy vấn (mở, lọc, sang trang) để lại đúng một dòng {@code AUDIT_LOG_VIEWED}
     * (feature 048, FR-017): người đọc nhật ký cũng phải để lại dấu vết.
     */
    @Transactional(readOnly = true)
    public AuditEventDto.Page search(String callerUserId, AuditSearchCriteria criteria, Integer limit, Integer offset) {
        adminAccessGuard.requireActiveAdmin(callerUserId);
        int pageSize = limit == null ? DEFAULT_LIMIT : Math.min(Math.max(limit, 1), MAX_LIMIT);
        int start = offset == null ? 0 : Math.max(offset, 0);
        var page = events.search(criteria, start, pageSize);
        auditRecorder.record(AuditEntry.adminOperation(
                AuditAction.AUDIT_LOG_VIEWED, callerUserId, describeQuery(criteria, start, pageSize)));
        return new AuditEventDto.Page(
                page.getContent().stream().map(AuditEventDto::from).toList(),
                page.getTotalElements());
    }

    /** Tóm tắt bộ lọc — chỉ trường có giá trị, để kiểm toán viên biết admin đã tìm gì. */
    static String describeQuery(AuditSearchCriteria criteria, int offset, int limit) {
        var summary = new StringJoiner("; ");
        appendIfPresent(summary, "action", criteria.action());
        appendIfPresent(summary, "actor", criteria.actorUserId());
        appendIfPresent(summary, "target", criteria.targetUserId());
        appendIfPresent(summary, "from", criteria.from());
        appendIfPresent(summary, "to", criteria.to());
        summary.add("offset=" + offset);
        summary.add("limit=" + limit);
        return summary.toString();
    }

    private static void appendIfPresent(StringJoiner summary, String name, Object value) {
        if (value != null) {
            summary.add(name + "=" + value);
        }
    }
}
