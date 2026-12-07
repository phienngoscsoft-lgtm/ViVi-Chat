package com.example.chat.chat.conversation.media;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;

/**
 * Feature 013 — 3 endpoint preview/paginated cho panel info:
 *   GET /api/conversations/{id}/media?type=image|video|both&limit=8&before=
 *   GET /api/conversations/{id}/files?limit=5&before=&fileType=DOCUMENT|SPREADSHEET|PRESENTATION|PDF|ARCHIVE|OTHER
 *   GET /api/conversations/{id}/links?limit=5&before=
 *
 * Tham số `before` là ISO-8601 timestamp; bỏ trống → trang đầu (mới nhất).
 */
@RestController
public class ConversationMediaController {

    private final ConversationMediaService service;

    public ConversationMediaController(ConversationMediaService service) {
        this.service = service;
    }

    @GetMapping("/api/conversations/{conversationId}/media")
    public ConversationMediaDtos.PageDto<ConversationMediaDtos.MediaItemDto> media(
            @PathVariable String conversationId,
            @RequestParam(name = "type", required = false, defaultValue = "both") String type,
            @RequestParam(name = "limit", required = false, defaultValue = "8") int limit,
            @RequestParam(name = "before", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant before,
            @RequestParam(name = "senderId", required = false) String senderId,
            @RequestParam(name = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
            @RequestParam(name = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.listMedia(viewerId, conversationId, type, limit, before, senderId, from, to);
    }

    @GetMapping("/api/conversations/{conversationId}/files")
    public ConversationMediaDtos.PageDto<ConversationMediaDtos.FileItemDto> files(
            @PathVariable String conversationId,
            @RequestParam(name = "limit", required = false, defaultValue = "5") int limit,
            @RequestParam(name = "before", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant before,
            @RequestParam(name = "senderId", required = false) String senderId,
            @RequestParam(name = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
            @RequestParam(name = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
            @RequestParam(name = "fileType", required = false) String fileType,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.listFiles(viewerId, conversationId, limit, before, senderId, from, to, fileType);
    }

    @GetMapping("/api/conversations/{conversationId}/links")
    public ConversationMediaDtos.PageDto<ConversationMediaDtos.LinkItemDto> links(
            @PathVariable String conversationId,
            @RequestParam(name = "limit", required = false, defaultValue = "5") int limit,
            @RequestParam(name = "before", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant before,
            @RequestParam(name = "senderId", required = false) String senderId,
            @RequestParam(name = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
            @RequestParam(name = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.listLinks(viewerId, conversationId, limit, before, senderId, from, to);
    }

    @GetMapping("/api/conversations/{conversationId}/texts")
    public ConversationMediaDtos.PageDto<ConversationMediaDtos.TextItemDto> texts(
            @PathVariable String conversationId,
            @RequestParam(name = "limit", required = false, defaultValue = "20") int limit,
            @RequestParam(name = "before", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant before,
            @RequestParam(name = "senderId", required = false) String senderId,
            @RequestParam(name = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
            @RequestParam(name = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.listTexts(viewerId, conversationId, limit, before, senderId, from, to);
    }

    @GetMapping("/api/conversations/{conversationId}/voices")
    public ConversationMediaDtos.PageDto<ConversationMediaDtos.VoiceItemDto> voices(
            @PathVariable String conversationId,
            @RequestParam(name = "limit", required = false, defaultValue = "10") int limit,
            @RequestParam(name = "before", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant before,
            @RequestParam(name = "senderId", required = false) String senderId,
            @RequestParam(name = "from", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
            @RequestParam(name = "to", required = false)
            @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        return service.listVoices(viewerId, conversationId, limit, before, senderId, from, to);
    }
}
