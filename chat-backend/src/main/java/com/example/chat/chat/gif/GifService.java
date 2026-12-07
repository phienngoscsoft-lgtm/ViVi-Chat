package com.example.chat.chat.gif;

import com.example.chat.chat.attachment.AttachmentDtos;
import com.example.chat.chat.attachment.AttachmentService;
import com.example.chat.common.ApiException;
import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Service;

/**
 * Tìm GIF trong kho KLIPY và đưa GIF đã chọn vào kho lưu trữ của chính hệ
 * thống.
 *
 * <p>GIF được <b>tải về MinIO</b> chứ không gửi link CDN của KLIPY: tin nhắn ảnh
 * đi qua đúng đường attachment sẵn có (xem trước, chuyển tiếp, tải về, tab media
 * đều dùng lại được) và lịch sử chat không hỏng nếu KLIPY gỡ GIF hoặc đổi tên
 * miền.
 */
@Service
public class GifService {

    private static final int DEFAULT_PER_PAGE = 24;
    private static final int MAX_PER_PAGE = 50;
    private static final int MIN_PER_PAGE = 8;

    private final KlipyGifClient klipy;
    private final AttachmentService attachmentService;
    private final GifPageCache pageCache;
    private final AppProperties.Gif cfg;

    public GifService(KlipyGifClient klipy, AttachmentService attachmentService,
                      GifPageCache pageCache, AppProperties props) {
        this.klipy = klipy;
        this.attachmentService = attachmentService;
        this.pageCache = pageCache;
        this.cfg = props.gif();
    }

    public boolean isEnabled() {
        return klipy.isConfigured();
    }

    public GifDtos.GifPage trending(int page, Integer perPage, String userId) {
        requireEnabled();
        final int normalizedPage = normalizePage(page);
        final int normalizedPerPage = normalizePerPage(perPage);
        return pageCache.get(
                "trending:" + normalizedPage + ":" + normalizedPerPage,
                () -> klipy.fetchTrending(normalizedPage, normalizedPerPage, userId));
    }

    public GifDtos.GifPage search(String query, int page, Integer perPage, String userId) {
        requireEnabled();
        if (query == null || query.isBlank()) {
            throw ApiException.badRequest("EMPTY_QUERY", "Thiếu từ khoá tìm kiếm");
        }
        final String normalizedQuery = query.trim();
        final int normalizedPage = normalizePage(page);
        final int normalizedPerPage = normalizePerPage(perPage);
        return pageCache.get(
                "search:" + normalizedQuery.toLowerCase() + ":" + normalizedPage + ":" + normalizedPerPage,
                () -> klipy.search(normalizedQuery, normalizedPage, normalizedPerPage, userId));
    }

    /**
     * Tải GIF theo {@code slug} về storage và trả attachment để client gắn vào
     * tin nhắn — cùng dạng phản hồi với upload file thường, nên client không cần
     * đường gửi riêng cho GIF.
     */
    public AttachmentDtos.UploadResponse importToAttachment(String slug, String userId) {
        requireEnabled();
        if (slug == null || slug.isBlank()) {
            throw ApiException.badRequest("EMPTY_SLUG", "Thiếu định danh GIF");
        }

        final long maxBytes = cfg.maxSendBytes();
        var sendable = klipy.findSendable(slug.trim(), maxBytes)
                .orElseThrow(() -> ApiException.notFound("GIF_NOT_FOUND", "GIF không còn tồn tại"));

        byte[] bytes = klipy.download(sendable.url(), maxBytes);
        var attachment = attachmentService.uploadBytes(bytes, buildFilename(slug), userId);

        // Sau khi đã có file trong tay mới báo lượt chia sẻ — báo trước rồi tải
        // hỏng sẽ làm sai thống kê của KLIPY.
        klipy.notifyShared(slug.trim(), userId);
        return attachment;
    }

    private void requireEnabled() {
        if (!isEnabled()) {
            throw new ApiException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE,
                    "GIF_DISABLED", "Tính năng GIF chưa được cấu hình");
        }
    }

    /** Tên file hiển thị khi tải về; slug đã là chuỗi an toàn dạng `hello-hi-662`. */
    private static String buildFilename(String slug) {
        String cleaned = slug.trim().replaceAll("[^a-zA-Z0-9_-]", "-");
        if (cleaned.length() > 60) {
            cleaned = cleaned.substring(0, 60);
        }
        return cleaned + ".gif";
    }

    private static int normalizePage(int page) {
        return page < 1 ? 1 : page;
    }

    private static int normalizePerPage(Integer perPage) {
        if (perPage == null) {
            return DEFAULT_PER_PAGE;
        }
        return Math.min(MAX_PER_PAGE, Math.max(MIN_PER_PAGE, perPage));
    }
}
