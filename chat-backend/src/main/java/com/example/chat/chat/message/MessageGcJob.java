package com.example.chat.chat.message;

import com.example.chat.chat.attachment.AttachmentReferenceCleaner;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.data.domain.Limit;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

/**
 * Job chạy ngầm định kỳ dọn tin nhắn đã xoá mềm hoặc thu hồi, vượt quá grace period
 * (30 ngày). Với mỗi tin:
 * 1. Xóa file đính kèm trên storage (MinIO/S3) — CHỈ khi không còn tin nhắn nào
 *    khác tham chiếu attachment đó (forward dùng chung object, FR-010 feature 016).
 * 2. Tin xoá mềm: xóa cứng dòng tin. Tin thu hồi: GIỮ dòng để lịch sử vẫn hiện "Tin
 *    nhắn đã được thu hồi" như Zalo, chỉ bỏ tham chiếu tệp. Giữ được vì nội dung đã bị
 *    xoá ngay lúc thu hồi — dòng còn lại chỉ vài trăm byte (rà soát DB 2026-09-26).
 */
@Component
public class MessageGcJob {

    private static final Logger log = LoggerFactory.getLogger(MessageGcJob.class);

    /** Con trỏ trước tin đầu tiên của bảng: mọi {@code (created_at, id)} thật đều lớn hơn. */
    private static final Instant CURSOR_START_CREATED_AT = Instant.EPOCH;
    private static final String CURSOR_START_ID = "";

    private final MessageRepository messageRepo;
    private final MessagePurgeService purgeService;
    private final AttachmentReferenceCleaner attachmentCleaner;
    private final Duration gracePeriod;
    private final int batchSize;

    public MessageGcJob(
            MessageRepository messageRepo,
            MessagePurgeService purgeService,
            AttachmentReferenceCleaner attachmentCleaner,
            @Value("${app.message.gc.grace-period:PT720H}") Duration gracePeriod,
            @Value("${app.message.gc.batch-size:500}") int batchSize) {
        this.messageRepo = messageRepo;
        this.purgeService = purgeService;
        this.attachmentCleaner = attachmentCleaner;
        this.gracePeriod = gracePeriod;
        this.batchSize = batchSize;
    }

    /**
     * Quét và dọn các tin nhắn xoá mềm / thu hồi đã hết hạn grace period, từng lô
     * {@code batchSize} tin một: giải tán một nhóm 100 nghìn tin thì 30 ngày sau job
     * không nạp cả 100 nghìn entity vào RAM cùng lúc (rà soát DB 2026-09-26).
     */
    @Scheduled(cron = "${app.message.gc.cron:0 0 2 * * *}")
    public void cleanup() {
        Instant before = Instant.now().minus(gracePeriod);
        Instant afterCreatedAt = CURSOR_START_CREATED_AT;
        String afterId = CURSOR_START_ID;
        int purged = 0;
        int failed = 0;

        List<MessageEntity> batch;
        do {
            batch = messageRepo.findGcCandidatesOlderThan(before, afterCreatedAt, afterId, Limit.of(batchSize));
            for (MessageEntity msg : batch) {
                if (purge(msg)) {
                    purged++;
                } else {
                    failed++;
                }
            }
            if (!batch.isEmpty()) {
                MessageEntity last = batch.get(batch.size() - 1);
                afterCreatedAt = last.getCreatedAt();
                afterId = last.getId();
            }
        } while (batch.size() == batchSize);

        if (purged + failed > 0) {
            log.info("Dọn tin nhắn xoá mềm / thu hồi quá hạn: đã dọn {}, lỗi {}", purged, failed);
        }
    }

    /** @return {@code true} nếu đã dọn xong tin; lỗi được log và để lần chạy sau thử lại. */
    private boolean purge(MessageEntity msg) {
        try {
            attachmentCleaner.cleanupAttachmentOf(msg);

            if (msg.isRecalled() && msg.getDeletedAt() == null) {
                messageRepo.forgetStorageReferenceOfRecalled(msg.getId(), msg.getCreatedAt());
                log.debug("Đã dọn tệp của tin đã thu hồi, giữ lại dòng tin: id={}", msg.getId());
                return true;
            }

            // Dọn con + xoá cứng đi qua một điểm duy nhất để không bao giờ bỏ sót bước dọn con
            purgeService.purge(msg.getId(), msg.getCreatedAt());
            log.debug("Đã xóa cứng tin nhắn khỏi DB: id={}", msg.getId());
            return true;
        } catch (Exception e) {
            log.error("Lỗi khi dọn dẹp tin nhắn id={}: {}", msg.getId(), e.getMessage(), e);
            return false;
        }
    }

}
