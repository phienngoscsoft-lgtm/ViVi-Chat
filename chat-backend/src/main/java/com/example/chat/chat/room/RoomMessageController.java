package com.example.chat.chat.room;

import com.example.chat.auth.AuthFilter;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

import java.util.List;

/**
 * Feature 014 — Endpoints gửi/đọc tin nhắn trong room.
 * Body request reuse {@link DmDtos.SendMessageRequest} để tin nhóm dùng chung
 * pipeline với DM (mọi loại text/attachment/sticker/contact/reply).
 */
@RestController
@RequestMapping("/api/rooms/{roomId}/messages")
public class RoomMessageController {

    private final RoomMessageService roomMessageService;

    public RoomMessageController(RoomMessageService roomMessageService) {
        this.roomMessageService = roomMessageService;
    }

    @PostMapping
    @RateLimit(type = RateLimitType.USER, capacity = 60, refillTokens = 60, refillSeconds = 60)
    public Mono<DmDtos.MessagePayload> send(
            @PathVariable String roomId,
            @Valid @RequestBody DmDtos.SendMessageRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return roomMessageService.sendMessage(userId, roomId, body);
    }

    @GetMapping
    public List<DmDtos.MessagePayload> history(
            @PathVariable String roomId,
            @RequestParam(required = false) String before,
            @RequestParam(required = false) Integer limit,
            @RequestParam(required = false) String until,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return roomMessageService.history(userId, roomId, before, limit, until);
    }
}
