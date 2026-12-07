package com.example.chat.audit;

import com.example.chat.user.AdminAccessGuard;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Đọc nhật ký kiểm toán cho admin (FR-005, FR-006). */
@Service
public class AuditQueryService {

    static final int DEFAULT_LIMIT = 50;
    static final int MAX_LIMIT = 200;

    private final AuditEventRepository events;
    private final AdminAccessGuard adminAccessGuard;

    public AuditQueryService(AuditEventRepository events, AdminAccessGuard adminAccessGuard) {
        this.events = events;
        this.adminAccessGuard = adminAccessGuard;
    }

    @Transactional(readOnly = true)
    public AuditEventDto.Page search(String callerUserId, AuditSearchCriteria criteria, Integer limit, Integer offset) {
        adminAccessGuard.requireActiveAdmin(callerUserId);
        int pageSize = limit == null ? DEFAULT_LIMIT : Math.min(Math.max(limit, 1), MAX_LIMIT);
        int start = offset == null ? 0 : Math.max(offset, 0);
        var page = events.search(criteria, start, pageSize);
        return new AuditEventDto.Page(
                page.getContent().stream().map(AuditEventDto::from).toList(),
                page.getTotalElements());
    }
}
