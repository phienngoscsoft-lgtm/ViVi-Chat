package com.example.chat.chat.mydocuments;

import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.common.outbox.OutboxService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Feature 031 (FR-014) — Dọn nội dung lưu tạm đã hết hạn trong kho cá nhân.
 *
 * <p>Chạy sau {@code MessageGcJob} (02:00) và {@code AttachmentGcJob} (02:30) để
 * ba job dọn không tranh nhau xoá cùng một object trong một phút.
 *
 * <p>Xoá đi qua đúng đường của màn dọn dẹp ({@code MyDocumentsCleanupService}),
 * nên quy tắc "chỉ xoá file khi không còn tin nào tham chiếu" áp dụng y hệt —
 * nội dung ở hội thoại khác dùng chung file không bị vạ lây (FR-015).
 *
 * <p>Nhân tiện dọn dòng mồ côi: bảng không có FK tới {@code messages} (bảng phân
 * mảnh) nên tin bị xoá cứng qua đường khác sẽ để lại dòng trỏ vào hư không.
 */
@Component
public class MyDocumentsExpiryJob {

    private static final Logger log = LoggerFactory.getLogger(MyDocumentsExpiryJob.class);

    /** Trần mỗi lượt quét mồ côi — dọn dần qua nhiều chu kỳ thay vì ôm một mẻ lớn. */
    private static final int ORPHAN_SCAN_LIMIT = 500;

    private final MyDocumentsItemRepository itemRepo;
    private final MyDocumentsCleanupService cleanupService;
    private final MyDocumentsStorageService storageService;
    private final OutboxService outboxService;

    public MyDocumentsExpiryJob(MyDocumentsItemRepository itemRepo,
                                MyDocumentsCleanupService cleanupService,
                                MyDocumentsStorageService storageService,
                                OutboxService outboxService) {
        this.itemRepo = itemRepo;
        this.cleanupService = cleanupService;
        this.storageService = storageService;
        this.outboxService = outboxService;
    }

    @Scheduled(cron = "${app.my-documents.expiry-cron:0 0 3 * * *}")
    @Transactional
    public void cleanup() {
        removeExpiredItems();
        removeOrphanItems();
    }

    private void removeExpiredItems() {
        var expired = itemRepo.findAllByStorageClassAndExpiresAtBefore(
                MyDocumentsItemEntity.StorageClass.TEMPORARY, Instant.now());
        if (expired.isEmpty()) {
            return;
        }
        log.info("Bắt đầu dọn nội dung lưu tạm hết hạn: {} mục", expired.size());

        // Gom theo chủ kho để mỗi người nhận ĐÚNG MỘT sự kiện cho cả đợt dọn,
        // thay vì một chuỗi sự kiện làm giao diện nhấp nháy từng mục.
        var removedByOwner = new LinkedHashMap<String, List<String>>();
        for (MyDocumentsItemEntity item : expired) {
            try {
                cleanupService.deleteItem(item);
                removedByOwner.computeIfAbsent(item.getOwnerId(), key -> new ArrayList<>())
                        .add(item.getMessageId());
            } catch (Exception e) {
                // Một mục lỗi không được làm hỏng cả đợt — chu kỳ sau thử lại,
                // cùng cách hai GC job đang làm.
                log.error("Lỗi khi dọn mục hết hạn messageId={}: {}",
                        item.getMessageId(), e.getMessage(), e);
            }
        }

        long now = Instant.now().toEpochMilli();
        for (Map.Entry<String, List<String>> entry : removedByOwner.entrySet()) {
            outboxService.saveEvent(ChannelNames.self(entry.getKey()),
                    MyDocumentsDtos.ItemsRemovedEvent.of(entry.getValue(),
                            MyDocumentsDtos.ItemsRemovedEvent.REASON_EXPIRED,
                            storageService.usedBytes(entry.getKey()), now));
        }
        log.info("Dọn nội dung lưu tạm hết hạn xong: {} kho bị ảnh hưởng", removedByOwner.size());
    }

    private void removeOrphanItems() {
        var orphans = itemRepo.findOrphans(ORPHAN_SCAN_LIMIT);
        if (orphans.isEmpty()) {
            return;
        }
        log.info("Dọn {} dòng mục kho mồ côi (tin nhắn không còn tồn tại)", orphans.size());
        for (MyDocumentsItemEntity orphan : orphans) {
            try {
                cleanupService.deleteItem(orphan);
            } catch (Exception e) {
                log.error("Lỗi khi dọn mục mồ côi messageId={}: {}",
                        orphan.getMessageId(), e.getMessage(), e);
            }
        }
    }
}
