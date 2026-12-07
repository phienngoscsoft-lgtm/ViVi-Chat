package com.example.chat.chat.mydocuments;

import com.example.chat.auth.AuthFilter;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import reactor.core.publisher.Mono;

import java.util.List;

/**
 * Feature 030 — Kho cá nhân "My Documents".
 *
 * <p>Mọi endpoint suy kho từ JWT, không nhận userId từ client — nên không có
 * đường nào chạm được vào kho của người khác (FR-005).
 */
@RestController
@RequestMapping("/api/me/documents")
public class MyDocumentsController {

    private final MyDocumentsProvisioningService provisioningService;
    private final MyDocumentsSaveService saveService;
    private final MyDocumentsMessageService messageService;

    public MyDocumentsController(MyDocumentsProvisioningService provisioningService,
                                 MyDocumentsSaveService saveService,
                                 MyDocumentsMessageService messageService) {
        this.provisioningService = provisioningService;
        this.saveService = saveService;
        this.messageService = messageService;
    }

    /** Lấy kho của người gọi, tạo ngay trong lần gọi này nếu chưa có (FR-002). */
    @GetMapping
    public MyDocumentsDtos.StoreResponse getStore(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        var store = provisioningService.getOrCreate(userId);
        return new MyDocumentsDtos.StoreResponse(
                store.getId(),
                ConversationEntity.TYPE_SELF,
                store.getCreatedAt() == null ? 0L : store.getCreatedAt().toEpochMilli());
    }

    /** Gửi nội dung trực tiếp vào kho (FR-012). */
    @PostMapping("/messages")
    @RateLimit(type = RateLimitType.USER, capacity = 60, refillTokens = 60, refillSeconds = 60)
    public Mono<DmDtos.MessagePayload> send(
            @Valid @RequestBody DmDtos.SendMessageRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return messageService.send(userId, body);
    }

    /** Đọc lịch sử kho — nguồn của tab "Tất cả" (FR-015). */
    @GetMapping("/messages")
    public List<DmDtos.MessagePayload> history(
            @RequestParam(required = false) Integer limit,
            @RequestParam(required = false) String before,
            @RequestParam(required = false) String until,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return messageService.history(userId, before, limit, until);
    }

    /** Lưu tin nhắn từ hội thoại bất kỳ vào kho (FR-008). */
    @PostMapping("/saves")
    public MyDocumentsDtos.SaveResponse save(
            @Valid @RequestBody MyDocumentsDtos.SaveRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return saveService.save(userId, body);
    }
}
