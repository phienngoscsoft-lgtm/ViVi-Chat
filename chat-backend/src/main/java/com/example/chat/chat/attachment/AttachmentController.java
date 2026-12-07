package com.example.chat.chat.attachment;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import jakarta.validation.Valid;

/**
 * Endpoint upload + cấp link tải attachment (Feature 008/016).
 *
 * <p>Auth: dùng `AuthFilter` chung cho mọi `/api/**` (userId từ JWT trong
 * Authorization header).
 */
@RestController
@RequestMapping("/api/attachments")
public class AttachmentController {

    private final AttachmentService service;

    public AttachmentController(AttachmentService service) {
        this.service = service;
    }

    @PostMapping
    @RateLimit(type = RateLimitType.USER, capacity = 20, refillTokens = 20, refillSeconds = 60)
    public AttachmentDtos.UploadResponse upload(
            @RequestParam("file") MultipartFile file,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        if (file == null || file.isEmpty()) {
            throw ApiException.badRequest("EMPTY_FILE", "Thiếu file");
        }
        return service.upload(file, userId);
    }

    @PostMapping("/presign")
    @RateLimit(type = RateLimitType.USER, capacity = 20, refillTokens = 20, refillSeconds = 60)
    public AttachmentDtos.PresignedUrlResponse getPresignedUrl(
            @RequestBody @Valid AttachmentDtos.PresignRequest req,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        if (req == null) {
            throw ApiException.badRequest("EMPTY_REQUEST", "Yêu cầu không được để trống");
        }
        if (req.name() == null || req.name().isBlank()) {
            throw ApiException.badRequest("EMPTY_NAME", "Thiếu tên file");
        }
        return service.getPresignedUrl(req, userId);
    }

    /**
     * Feature 016 (FR-004/FR-016) — Refresh link tải khi presigned URL trong
     * payload hết hạn. Capacity 120/phút đủ cho gallery lớn nhưng chặn dò quét.
     */
    @GetMapping("/{id}/url")
    @RateLimit(type = RateLimitType.USER, capacity = 120, refillTokens = 120, refillSeconds = 60)
    public AttachmentDtos.RefreshUrlResponse refreshUrl(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        return service.refreshUrl(id, userId);
    }

    private static void requireUser(String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
    }
}
