package com.example.chat.chat.call;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

/**
 * Feature 017 — Control-plane cuộc gọi (contracts/call-api.yaml). Chỉ nhận
 * HTTP + validate shape; toàn bộ nghiệp vụ ở {@link CallLifecycleService}.
 */
@RestController
@RequestMapping("/api/calls")
public class CallController {

    private final CallLifecycleService callService;

    public CallController(CallLifecycleService callService) {
        this.callService = callService;
    }

    /** Bắt đầu cuộc gọi (FR-001) — hội thoại đã có cuộc gọi sống thì join cuộc đó. */
    @PostMapping
    public CallDtos.JoinInfo create(
            @Valid @RequestBody CallDtos.CreateCallRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        return callService.createCall(userId, body);
    }

    /** Chấp nhận lời mời / tham gia cuộc gọi đang diễn ra (FR-003, FR-014). */
    @PostMapping("/{id}/accept")
    public CallDtos.JoinInfo accept(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        return callService.accept(userId, id);
    }

    /**
     * Mời thêm người vào cuộc gọi đang diễn ra (mô hình Zalo). Chỉ người đang
     * trong cuộc gọi mới mời được; khách được mời chỉ tham gia phiên gọi.
     */
    @PostMapping("/{id}/invite")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    // Mỗi lượt mời làm điện thoại người nhận đổ chuông — không giới hạn thì một người
    // trong cuộc gọi đổ chuông liên tục được cả công ty (SEC-18).
    @RateLimit(type = RateLimitType.USER, capacity = 10, refillTokens = 10, refillSeconds = 60)
    public void invite(
            @PathVariable String id,
            @Valid @RequestBody CallDtos.InviteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        callService.inviteParticipants(userId, id, body.userIds());
    }

    /** Từ chối lời mời (FR-003). */
    @PostMapping("/{id}/decline")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void decline(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        callService.decline(userId, id);
    }

    /** Người gọi hủy khi đang đổ chuông (FR-004). */
    @PostMapping("/{id}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void cancel(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        callService.cancel(userId, id);
    }

    /** Chủ động rời cuộc gọi (FR-006) — fallback khi webhook chậm. */
    @PostMapping("/{id}/leave")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void leave(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        callService.leave(userId, id);
    }

    /**
     * Feature 018 — Trạng thái cuộc gọi theo id (trả cả khi đã kết thúc). Client
     * dùng xác minh cuộc gọi còn đổ chuông trước khi hiển thị UI từ push (FR-003/018).
     */
    @GetMapping("/{id}")
    public CallDtos.CallResponse get(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        return callService.getCall(userId, id);
    }

    /** Cuộc gọi đang sống của một hội thoại (banner FR-013); null nếu không có. */
    @GetMapping("/active")
    public CallDtos.CallResponse active(
            @RequestParam String conversationId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        requireAuth(userId);
        var call = callService.findLiveByConversation(userId, conversationId);
        if (call == null) {
            return null;
        }
        return CallDtos.CallResponse.of(call, callService.joinedCount(call.getId()));
    }

    private static void requireAuth(String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
    }
}
