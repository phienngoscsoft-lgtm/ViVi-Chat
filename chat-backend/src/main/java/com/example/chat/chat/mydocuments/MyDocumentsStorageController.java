package com.example.chat.chat.mydocuments;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 031 — Dung lượng kho cá nhân và màn dọn dẹp.
 *
 * <p>Tách khỏi {@code MyDocumentsController} (đợt 1, lo việc gửi và lưu) vì đây
 * là một nhóm nghiệp vụ khác: đo và dọn. Cùng quy ước bảo mật — kho suy từ JWT,
 * không nhận userId từ client.
 */
@RestController
@RequestMapping("/api/me/documents")
public class MyDocumentsStorageController {

    private final MyDocumentsStorageService storageService;
    private final MyDocumentsCleanupService cleanupService;

    public MyDocumentsStorageController(MyDocumentsStorageService storageService,
                                        MyDocumentsCleanupService cleanupService) {
        this.storageService = storageService;
        this.cleanupService = cleanupService;
    }

    /** Mức đã dùng, hạn mức và phân rã theo loại nội dung (FR-001 → FR-006). */
    @GetMapping("/storage")
    public MyDocumentsDtos.StorageUsageResponse storage(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return storageService.usage(userId);
    }

    /** Danh sách nội dung chiếm dung lượng, mặc định nặng nhất lên đầu (FR-018, FR-019). */
    @GetMapping("/items")
    public MyDocumentsDtos.CleanupItemPage items(
            @RequestParam(required = false) String sort,
            @RequestParam(required = false) String kind,
            @RequestParam(required = false) String storageClass,
            @RequestParam(required = false) Integer limit,
            @RequestParam(required = false) String cursor,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return cleanupService.list(userId, sort, kind, storageClass, limit, cursor);
    }

    /** Xoá thật nhiều mục một lượt và giải phóng dung lượng (FR-022 → FR-025). */
    @PostMapping("/items/delete")
    @RateLimit(type = RateLimitType.USER, capacity = 30, refillTokens = 30, refillSeconds = 60)
    public MyDocumentsDtos.DeleteItemsResponse deleteItems(
            @Valid @RequestBody MyDocumentsDtos.DeleteItemsRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return cleanupService.deleteItems(userId, body.messageIds());
    }

    /** Giữ dài hạn một mục đang ở diện lưu tạm (FR-013). */
    @PostMapping("/items/{messageId}/keep")
    public MyDocumentsDtos.KeepItemResponse keep(
            @PathVariable String messageId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return cleanupService.keepPermanently(userId, messageId);
    }
}
