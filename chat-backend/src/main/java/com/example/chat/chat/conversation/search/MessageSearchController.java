package com.example.chat.chat.conversation.search;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;

/**
 * Feature 018 — Search-in-Conversation endpoint.
 *
 * <pre>
 *   GET /api/chat/dm/{peerId}/search?q=hello&senderId=&from=2026-05-01&to=2026-05-19&scope=text&limit=20&before=...
 * </pre>
 *
 * <p>{@code from}/{@code to} là date (YYYY-MM-DD); server convert thành Instant
 * tại UTC 00:00 (inclusive) cho {@code from} và 23:59:59.999 cho {@code to}.
 * Cách này khớp UX picker FE (chọn nguyên ngày).
 */
@RestController
public class MessageSearchController {

    private final MessageSearchService service;

    public MessageSearchController(MessageSearchService service) {
        this.service = service;
    }

    @GetMapping("/api/chat/dm/{peerId}/search")
    @RateLimit(type = RateLimitType.USER, capacity = 15, refillTokens = 15, refillSeconds = 60)
    public MessageSearchDtos.SearchPage<MessageSearchDtos.SearchHitDto> search(
            @PathVariable String peerId,
            @RequestParam("q") String q,
            @RequestParam(value = "senderId", required = false) String senderId,
            @RequestParam(value = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam(value = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(value = "scope", required = false, defaultValue = "text") String scope,
            @RequestParam(value = "limit", required = false, defaultValue = "20") int limit,
            @RequestParam(value = "before", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant before,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");

        Instant fromInstant = from == null ? null : from.atStartOfDay(ZoneOffset.UTC).toInstant();
        // to-inclusive: cộng 1 ngày trừ 1 microsecond để bao trọn ngày được chọn.
        Instant toInstant = to == null ? null
                : to.plusDays(1).atStartOfDay(ZoneOffset.UTC).toInstant().minusNanos(1);

        return service.search(
                viewerId, peerId, q, senderId,
                fromInstant, toInstant,
                MessageSearchDtos.SearchScope.fromString(scope),
                limit, before);
    }
}
