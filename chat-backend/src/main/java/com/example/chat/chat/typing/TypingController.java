package com.example.chat.chat.typing;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

/**
 * Feature 004 — Endpoint phát tín hiệu typing trong DM 1-1.
 *
 * <pre>
 * POST /api/chat/dm/{peerId}/typing
 * Authorization: Bearer &lt;jwt&gt;
 * </pre>
 *
 * Luôn trả 204 No Content khi auth + peer hợp lệ, bất kể publish thực sự
 * xảy ra hay bị drop bởi rate-limit (xem research.md R8).
 */
@RestController
@RequestMapping("/api/chat/dm")
public class TypingController {

    private final TypingService typingService;

    public TypingController(TypingService typingService) {
        this.typingService = typingService;
    }

    @PostMapping("/{peerId}/typing")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public Mono<Void> sendTyping(
            @PathVariable String peerId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return typingService.publishTyping(userId, peerId);
    }
}
