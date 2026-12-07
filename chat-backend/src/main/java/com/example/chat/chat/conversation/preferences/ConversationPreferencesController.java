package com.example.chat.chat.conversation.preferences;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 013 — Toggle pin / mute cho conversation hiện hành. Cả 2 endpoint
 * idempotent (PUT) — gọi nhiều lần cùng giá trị OK.
 */
@RestController
public class ConversationPreferencesController {

    private final ConversationPreferencesService service;

    public ConversationPreferencesController(ConversationPreferencesService service) {
        this.service = service;
    }

    @PutMapping("/api/conversations/{conversationId}/pin")
    public ConversationPreferencesDtos.PinResponse pin(
            @PathVariable String conversationId,
            @RequestBody ConversationPreferencesDtos.PinRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.setPin(viewerId, conversationId, body.pinned());
    }

    @PutMapping("/api/conversations/{conversationId}/mute")
    public ConversationPreferencesDtos.MuteResponse mute(
            @PathVariable String conversationId,
            @RequestBody ConversationPreferencesDtos.MuteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.setMute(viewerId, conversationId, body.durationMinutes());
    }

    @PutMapping("/api/conversations/{conversationId}/tag")
    public ConversationPreferencesDtos.TagResponse tag(
            @PathVariable String conversationId,
            @RequestBody ConversationPreferencesDtos.TagRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.setTag(viewerId, conversationId, body.tagId());
    }

    @PutMapping("/api/conversations/{conversationId}/move-to-khac")
    public ConversationPreferencesDtos.MoveToKhacResponse moveToKhac(
            @PathVariable String conversationId,
            @RequestBody ConversationPreferencesDtos.MoveToKhacRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.setMovedToKhac(viewerId, conversationId, body.movedToKhac());
    }

    @PutMapping("/api/conversations/{conversationId}/nickname")
    public void setNickname(
            @PathVariable String conversationId,
            @RequestBody ConversationPreferencesDtos.NicknameRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        service.setNickname(viewerId, conversationId, body.targetUserId(), body.nickname());
    }
}
