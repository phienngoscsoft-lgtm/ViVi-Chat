package com.example.chat.chat.linkpreview;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.message.MessageMetadata;
import com.example.chat.chat.message.MessageRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Async;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Feature 017 — Orchestrator giữa {@link LinkPreviewFetcher}, {@link MessageRepository}
 * và Centrifugo. Chạy ASYNC ngoài request hiện hành để tin nhắn vẫn được gửi
 * nhanh; client refresh card khi nhận event realtime.
 */
@Service
public class LinkPreviewService {

    private static final Logger log = LoggerFactory.getLogger(LinkPreviewService.class);

    private final LinkPreviewFetcher fetcher;
    private final MessageRepository messageRepo;
    private final CentrifugoClient centrifugo;

    public LinkPreviewService(LinkPreviewFetcher fetcher,
                              MessageRepository messageRepo,
                              CentrifugoClient centrifugo) {
        this.fetcher = fetcher;
        this.messageRepo = messageRepo;
        this.centrifugo = centrifugo;
    }

    /**
     * Fetch metadata cho 1 message vừa save. Chạy đồng bộ trong Background Task Runner.
     *
     * <p>Tham số {@code dmChannel} là kênh Centrifugo (vd
     * {@code chat:dm:alice_bob}); nếu null thì không publish event (vd test).
     */
    public void fetchAndPersist(String messageId, String firstUrl, String dmChannel) {
        if (firstUrl == null || firstUrl.isBlank()) return;
        // URL đầy đủ và tiêu đề trang là nội dung tin nhắn (link tài liệu chia sẻ, link
        // đặt lại mật khẩu…) — chỉ ghi ở DEBUG; mức INFO chỉ còn host (SEC-22).
        log.debug("Link preview: fetching url={} for message={}", firstUrl, messageId);
        var meta = fetcher.fetch(firstUrl);
        if (meta == null) {
            log.info("Link preview: NO_METADATA host={} message={} (host blocked, timeout, "
                    + "non-2xx, or page có không OG meta + không <title>)",
                    hostOf(firstUrl), messageId);
            return;
        }
        log.debug("Link preview: fetched title={} image={} site={} for message={}",
                meta.title(), meta.imageUrl(), meta.siteName(), messageId);
        if (!persist(messageId, meta)) {
            log.info("Link preview: persist skipped message={} (recalled hoặc đã bị xoá)",
                    messageId);
            return;
        }
        if (dmChannel != null) {
            var event = LinkPreviewDtos.LinkPreviewUpdatedEvent.of(
                    messageId,
                    new LinkPreviewDtos.LinkPreviewRef(
                            firstUrl,
                            meta.title(), meta.description(),
                            meta.imageUrl(), meta.siteName()));
            log.debug("Link preview: publishing event channel={} message={}", dmChannel, messageId);
            centrifugo.publish(dmChannel, event).subscribe(
                    ok -> log.debug("Link preview: published OK message={}", messageId),
                    err -> log.warn("Link preview: publish failed message={}: {}",
                            messageId, err.getMessage())
            );
        }
    }

    /**
     * Gắn preview vào tin nếu tin còn sống.
     *
     * <p>Bước đọc ở đây chỉ để lấy {@code created_at} (khoá phân vùng) và thoát sớm.
     * Việc quyết định "tin còn sống không" nằm trong câu UPDATE có điều kiện: bước
     * này chạy nền, người gửi hoàn toàn có thể thu hồi tin ngay giữa lúc đọc và lúc
     * ghi — ghi lại cả dòng theo bản đã đọc từng làm tin thu hồi hiện lại (P3).
     *
     * @return {@code true} nếu preview đã được gắn
     */
    @Transactional
    public boolean persist(String messageId, LinkPreviewDtos.LinkPreviewMetadata meta) {
        var message = messageRepo.jdbcFindById(messageId).orElse(null);
        if (message == null) {
            log.debug("Message {} disappeared before link preview persisted", messageId);
            return false;
        }
        // Nội dung đã thu hồi không được mang preview theo.
        if (message.isRecalled()) {
            return false;
        }
        var patch = new MessageMetadata();
        patch.setLinkTitle(meta.title());
        patch.setLinkDescription(meta.description());
        patch.setLinkImageUrl(meta.imageUrl());
        patch.setLinkSiteName(meta.siteName());
        return messageRepo.jdbcMergeMetadataIfLive(messageId, message.getCreatedAt(), patch);
    }

    private static String hostOf(String url) {
        try {
            return java.net.URI.create(url).getHost();
        } catch (IllegalArgumentException e) {
            return "(url không hợp lệ)";
        }
    }
}
