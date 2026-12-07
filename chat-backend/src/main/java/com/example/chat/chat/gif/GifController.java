package com.example.chat.chat.gif;

import com.example.chat.auth.AuthFilter;
import com.example.chat.chat.attachment.AttachmentDtos;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Tab GIF trong bảng chọn của composer: duyệt GIF thịnh hành, tìm theo từ khoá,
 * và đưa GIF đã chọn vào kho lưu trữ để gửi.
 *
 * <p>Backend đứng giữa thay vì cho client gọi thẳng KLIPY: API key không lộ ra
 * ngoài, và mọi lượt gọi đi qua rate-limit của hệ thống.
 */
@RestController
@RequestMapping("/api/gifs")
public class GifController {

    private final GifService service;

    public GifController(GifService service) {
        this.service = service;
    }

    /** Cho client biết có nên hiện tab GIF hay không (chưa cấu hình key → ẩn). */
    @GetMapping("/config")
    public GifConfigResponse config() {
        return new GifConfigResponse(service.isEnabled());
    }

    @GetMapping("/trending")
    @RateLimit(type = RateLimitType.USER, capacity = 60, refillTokens = 60, refillSeconds = 60)
    public GifDtos.GifPage trending(
            @RequestParam(defaultValue = "1") int page,
            @RequestParam(required = false) Integer perPage,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        return service.trending(page, perPage, userId);
    }

    @GetMapping("/search")
    @RateLimit(type = RateLimitType.USER, capacity = 60, refillTokens = 60, refillSeconds = 60)
    public GifDtos.GifPage search(
            @RequestParam String q,
            @RequestParam(defaultValue = "1") int page,
            @RequestParam(required = false) Integer perPage,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        return service.search(q, page, perPage, userId);
    }

    /**
     * Tải GIF về storage và trả attachment; client gửi tiếp bằng
     * {@code SendMessageRequest.attachment.attachmentId} như ảnh thường.
     */
    @PostMapping("/{slug}/import")
    @RateLimit(type = RateLimitType.USER, capacity = 20, refillTokens = 20, refillSeconds = 60)
    public AttachmentDtos.UploadResponse importGif(
            @PathVariable String slug,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        return service.importToAttachment(slug, userId);
    }

    public record GifConfigResponse(boolean enabled) {}

    private static void requireUser(String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
    }
}
