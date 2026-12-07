package com.example.chat.audit;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;

/** {@code GET /api/audit-events} — nhật ký kiểm toán cho admin (feature 042). */
@RestController
@RequestMapping("/api/audit-events")
public class AuditController {

    private final AuditQueryService queryService;

    public AuditController(AuditQueryService queryService) {
        this.queryService = queryService;
    }

    @GetMapping
    public AuditEventDto.Page list(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @RequestParam(name = "action", required = false) String action,
            @RequestParam(name = "actorUserId", required = false) String actorUserId,
            @RequestParam(name = "targetUserId", required = false) String targetUserId,
            @RequestParam(name = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
            @RequestParam(name = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
            @RequestParam(name = "limit", required = false) Integer limit,
            @RequestParam(name = "offset", required = false) Integer offset) {
        var criteria = new AuditSearchCriteria(parseAction(action), blankToNull(actorUserId),
                blankToNull(targetUserId), from, to);
        return queryService.search(callerUserId, criteria, limit, offset);
    }

    private static AuditAction parseAction(String raw) {
        if (raw == null || raw.isBlank()) {
            return null;
        }
        try {
            return AuditAction.valueOf(raw.trim());
        } catch (IllegalArgumentException e) {
            throw ApiException.badRequest("VALIDATION_FAILED", "Loại sự kiện không hợp lệ: " + raw);
        }
    }

    private static String blankToNull(String value) {
        return value == null || value.isBlank() ? null : value.trim();
    }
}
