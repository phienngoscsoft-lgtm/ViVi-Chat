package com.example.chat.chat.poll;

import com.example.chat.auth.AuthFilter;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

import java.util.List;

@RestController
@RequestMapping("/api/polls")
public class PollController {

    private final PollService pollService;

    public PollController(PollService pollService) {
        this.pollService = pollService;
    }

    /** Tạo bình chọn → trả về tin nhắn card poll vừa tạo. */
    @PostMapping
    public DmDtos.MessagePayload create(
            @Valid @RequestBody PollDtos.CreatePollRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pollService.createPoll(userId, body);
    }

    /**
     * Bình chọn của một hội thoại cho Bảng tin hội thoại (tab "Bình chọn"),
     * mới nhất trước. Truyền {@code conversationId} (nhóm) hoặc {@code peerId} (DM).
     */
    @GetMapping
    public List<PollDtos.PollRef> listForBoard(
            @RequestParam(required = false) String conversationId,
            @RequestParam(required = false) String peerId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pollService.listPollsForBoard(userId, conversationId, peerId);
    }

    /** Bỏ phiếu / đổi phiếu → trả về trạng thái poll mới nhất. */
    @PostMapping("/{id}/vote")
    public PollDtos.PollRef vote(
            @PathVariable String id,
            @Valid @RequestBody PollDtos.VoteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pollService.vote(userId, id, body.optionIds());
    }

    /** Đóng bình chọn (người tạo hoặc admin nhóm). */
    @PostMapping("/{id}/close")
    public PollDtos.PollRef close(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pollService.close(userId, id);
    }
}
