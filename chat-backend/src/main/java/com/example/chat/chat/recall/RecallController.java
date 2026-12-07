package com.example.chat.chat.recall;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/**
 * Thu hồi tin nhắn trong DM và nhóm:
 *   POST /api/chat/messages/{messageId}/recall  → 200 (idempotent, single)
 *   POST /api/chat/messages/recall/batch        → 200 (idempotent, multi-select)
 *
 * Single không có body — recall xác định bởi caller (sender) + messageId.
 * Batch nhận danh sách messageIds trong body.
 */
@RestController
public class RecallController {

    private final RecallService recallService;

    public RecallController(RecallService recallService) {
        this.recallService = recallService;
    }

    @PostMapping("/api/chat/messages/{messageId}/recall")
    public MessageRecallDtos.RecallResponse recall(
            @PathVariable String messageId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return recallService.recall(userId, messageId);
    }

    @PostMapping("/api/chat/messages/recall/batch")
    public MessageRecallDtos.RecallBatchResponse recallBatch(
            @Valid @RequestBody MessageRecallDtos.RecallBatchRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return recallService.recallBatch(userId, body.messageIds());
    }
}
