package com.example.chat.chat.conversation;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class ConversationsController {

    private final ConversationsService service;

    public ConversationsController(ConversationsService service) {
        this.service = service;
    }

    @GetMapping("/api/conversations")
    public ConversationsDtos.ConversationsListResponse list(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.list(viewerId);
    }

    @PostMapping("/api/conversations/{conversationId}/read")
    public void markAsRead(
            @PathVariable("conversationId") String conversationId,
            @org.springframework.web.bind.annotation.RequestParam(name = "messageId", required = false) String messageId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        service.markAsRead(viewerId, conversationId, messageId);
    }

    @PostMapping("/api/conversations/read-all")
    public void markAllAsRead(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        service.markAllAsRead(viewerId);
    }

    @PostMapping("/api/conversations/{conversationId}/unread")
    public void markAsUnread(
            @PathVariable("conversationId") String conversationId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        service.markAsUnread(viewerId, conversationId);
    }

    @PostMapping("/api/conversations/{conversationId}/clear-history")
    public void clearHistory(
            @PathVariable("conversationId") String conversationId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        service.clearHistory(viewerId, conversationId);
    }

    /**
     * Xóa hội thoại khỏi danh sách của người gọi (kiểu Zalo). Không rời nhóm,
     * không ảnh hưởng đối phương; hội thoại quay lại khi có tin nhắn mới.
     */
    @DeleteMapping("/api/conversations/{conversationId}")
    public void deleteForViewer(
            @PathVariable("conversationId") String conversationId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        service.deleteForViewer(viewerId, conversationId);
    }

    @GetMapping("/api/conversations/unread-sync")
    public java.util.Map<String, Integer> getUnreadSync(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.getUnreadSync(viewerId);
    }
}
