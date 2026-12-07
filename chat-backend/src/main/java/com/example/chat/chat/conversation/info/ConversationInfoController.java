package com.example.chat.chat.conversation.info;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 013 — REST endpoints cho panel "Thông tin hội thoại".
 * <p>
 * Hỗ trợ 2 cách lookup:
 * <ul>
 *   <li>{@code GET /api/conversations/{conversationId}/info} — khi đã biết
 *       conversationId (vd từ list conversations).</li>
 *   <li>{@code GET /api/chat/dm/{peerId}/info} — khi chỉ có peerId
 *       (mobile route, hoặc lần đầu mở DM chưa tạo conversation).</li>
 * </ul>
 */
@RestController
public class ConversationInfoController {

    private final ConversationInfoService service;

    public ConversationInfoController(ConversationInfoService service) {
        this.service = service;
    }

    @GetMapping("/api/conversations/{conversationId}/info")
    public ConversationInfoDtos.ConversationInfoDto byConversationId(
            @PathVariable String conversationId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.getInfo(viewerId, conversationId);
    }

    @GetMapping("/api/chat/dm/{peerId}/info")
    public ConversationInfoDtos.ConversationInfoDto byPeerId(
            @PathVariable String peerId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.getInfoByPeer(viewerId, peerId);
    }
}
