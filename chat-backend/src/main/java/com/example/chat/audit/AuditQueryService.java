package com.example.chat.audit;

import com.example.chat.common.ApiException;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** Đọc nhật ký kiểm toán cho admin (FR-005, FR-006). */
@Service
public class AuditQueryService {

    static final int DEFAULT_LIMIT = 50;
    static final int MAX_LIMIT = 200;

    private final AuditEventRepository events;
    private final UserRepository users;

    public AuditQueryService(AuditEventRepository events, UserRepository users) {
        this.events = events;
        this.users = users;
    }

    @Transactional(readOnly = true)
    public AuditEventDto.Page search(String callerUserId, AuditSearchCriteria criteria, Integer limit, Integer offset) {
        requireActiveAdmin(callerUserId);
        int pageSize = limit == null ? DEFAULT_LIMIT : Math.min(Math.max(limit, 1), MAX_LIMIT);
        int start = offset == null ? 0 : Math.max(offset, 0);
        var page = events.search(criteria, start, pageSize);
        return new AuditEventDto.Page(
                page.getContent().stream().map(AuditEventDto::from).toList(),
                page.getTotalElements());
    }

    private void requireActiveAdmin(String callerUserId) {
        if (callerUserId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        boolean isActiveAdmin = users.findById(callerUserId)
                .map(caller -> caller.isAdmin() && caller.isActive())
                .orElse(false);
        if (!isActiveAdmin) {
            throw ApiException.forbidden("FORBIDDEN", "Chỉ tài khoản quản trị mới xem được nhật ký hoạt động.");
        }
    }
}
