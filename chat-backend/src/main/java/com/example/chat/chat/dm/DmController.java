package com.example.chat.chat.dm;

import com.example.chat.auth.AuthFilter;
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

@RestController
@RequestMapping("/api/chat/dm")
public class DmController {

    private final DmService dmService;

    public DmController(DmService dmService) {
        this.dmService = dmService;
    }

    @PostMapping("/{peerId}/messages")
    @RateLimit(type = RateLimitType.USER, capacity = 60, refillTokens = 60, refillSeconds = 60)
    public Mono<DmDtos.MessagePayload> send(
            @PathVariable String peerId,
            @Valid @RequestBody DmDtos.SendMessageRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return dmService.send(userId, peerId, body);
    }

    @GetMapping("/{peerId}/messages")
    public DmDtos.HistoryResponse history(
            @PathVariable String peerId,
            @RequestParam(required = false) Integer limit,
            @RequestParam(required = false) String before,
            @RequestParam(required = false) String until,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return dmService.history(userId, peerId, limit, before, until);
    }
}
