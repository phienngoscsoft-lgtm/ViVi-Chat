package com.example.chat.chat.call.interaction;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

/**
 * Feature 022 — REST bình chọn trong cuộc gọi. Chỉ nhận HTTP + uỷ cho service
 * (Constitution II). Quyền host/participant kiểm trong {@link CallPollService}.
 */
@RestController
@RequestMapping("/api/calls/{callId}/polls")
public class CallPollController {

    private final CallPollService pollService;

    public CallPollController(CallPollService pollService) {
        this.pollService = pollService;
    }

    /** Host tạo bình chọn. */
    @PostMapping
    public CallInteractionDtos.PollView create(
            @PathVariable String callId,
            @Valid @RequestBody CallInteractionDtos.CreatePollRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return pollService.createPoll(requireUser(userId), callId, body);
    }

    /** Participant bỏ phiếu (khoá sau submit). */
    @PostMapping("/{pollId}/vote")
    public CallInteractionDtos.PollView vote(
            @PathVariable String callId,
            @PathVariable String pollId,
            @Valid @RequestBody CallInteractionDtos.VoteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return pollService.vote(requireUser(userId), callId, pollId, body.optionIds());
    }

    /** Host đóng bình chọn. */
    @PostMapping("/{pollId}/close")
    public CallInteractionDtos.PollView close(
            @PathVariable String callId,
            @PathVariable String pollId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return pollService.close(requireUser(userId), callId, pollId);
    }

    /** Trạng thái hiện tại — dùng khi join giữa chừng / khôi phục sau mất kết nối. */
    @GetMapping
    public CallInteractionDtos.PollsSnapshot list(
            @PathVariable String callId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return pollService.getPolls(requireUser(userId), callId);
    }

    private String requireUser(String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return userId;
    }
}
