package com.example.chat.chat.reaction;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Endpoint set/clear reaction của caller trên một message DM.
 *
 * Dùng 1 verb PUT cho cả "đặt", "đổi" và "bỏ" — body `{emoji: null}` để bỏ.
 * Đơn giản hơn so với chia PUT/DELETE riêng và phù hợp với toggle UI ở client.
 */
@RestController
@RequestMapping("/api/chat/messages")
public class ReactionController {

    private final ReactionService reactionService;

    public ReactionController(ReactionService reactionService) {
        this.reactionService = reactionService;
    }

    @PutMapping("/{messageId}/reactions/me")
    public ReactionDtos.ReactionsResponse setMyReaction(
            @PathVariable String messageId,
            @Valid @RequestBody ReactionDtos.SetReactionRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return reactionService.setReaction(userId, messageId, body.emoji());
    }
}
