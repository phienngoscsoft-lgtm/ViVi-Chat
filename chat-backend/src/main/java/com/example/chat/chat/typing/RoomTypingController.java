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
 * Feature 014 — Endpoint phát tín hiệu typing trong nhóm.
 *
 * <pre>
 * POST /api/rooms/{roomId}/typing
 * Authorization: Bearer &lt;jwt&gt;
 * </pre>
 *
 * Luôn trả 204 No Content khi auth + membership hợp lệ, bất kể publish thực sự
 * xảy ra hay bị drop bởi rate-limit (đối xứng với {@link TypingController} của DM).
 */
@RestController
@RequestMapping("/api/rooms")
public class RoomTypingController {

    private final TypingService typingService;

    public RoomTypingController(TypingService typingService) {
        this.typingService = typingService;
    }

    @PostMapping("/{roomId}/typing")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public Mono<Void> sendTyping(
            @PathVariable String roomId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return typingService.publishRoomTyping(userId, roomId);
    }
}
