package com.example.chat.chat.linkpreview;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 017 — Endpoint DEBUG để verify {@link LinkPreviewFetcher} từ
 * browser/curl mà không cần đọc log backend.
 *
 * <pre>
 *   GET /api/debug/link-preview?url=https://github.com/anthropics/claude-code
 * </pre>
 *
 * Trả {@link LinkPreviewDtos.LinkPreviewMetadata} nếu fetch OK, hoặc
 * {@code 404 NOT_FOUND error=NO_METADATA} nếu fetcher return null
 * (host blocked / timeout / non-2xx / trang không có OG meta + không title).
 *
 * <p><b>Bảo mật (SEC-03):</b> endpoint cho phép user đã đăng nhập bơm URL tùy ý
 * để server fetch → là bề mặt SSRF. Vì vậy bean chỉ được đăng ký khi
 * {@code app.link-preview.debug-enabled=true} (mặc định <b>false</b>) → tắt hoàn
 * toàn ở production; chỉ bật ở dev qua {@code application-dev.yml}.
 */
@RestController
@ConditionalOnProperty(name = "app.link-preview.debug-enabled", havingValue = "true")
public class LinkPreviewDebugController {

    private final LinkPreviewFetcher fetcher;

    public LinkPreviewDebugController(LinkPreviewFetcher fetcher) {
        this.fetcher = fetcher;
    }

    @GetMapping("/api/debug/link-preview")
    public LinkPreviewDtos.LinkPreviewMetadata fetch(
            @RequestParam("url") String url,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");
        var meta = fetcher.fetch(url);
        if (meta == null) {
            throw ApiException.notFound(
                    "NO_METADATA",
                    "Fetcher trả null — kiểm tra: scheme https?, host public, trang có "
                    + "OG meta hoặc <title>, server có internet outbound.");
        }
        return meta;
    }
}
