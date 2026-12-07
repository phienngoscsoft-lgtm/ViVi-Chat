package com.example.chat.chat.attachment;

import com.example.chat.config.AppProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

/**
 * Feature 016 (FR-009/FR-010) — Job dọn file mồ côi: attachment ở trạng thái
 * PENDING (đã upload nhưng không bao giờ gắn vào tin nhắn) quá hạn
 * {@code app.attachment.orphan-hours} (mặc định 24h) → xoá object khỏi storage
 * + đánh dấu DELETED.
 *
 * <p>PENDING quá hạn chắc chắn mồ côi vì mọi lượt gắn vào tin nhắn đều chuyển
 * trạng thái ATTACHED ngay trong transaction gửi tin. File ATTACHED không bao
 * giờ bị job này đụng tới (FR-010).
 *
 * <p>Nếu xoá object lỗi (storage tạm mất kết nối) → giữ nguyên trạng thái,
 * chu kỳ sau thử lại (delete idempotent).
 *
 * <p>Mỗi tệp được xử lý trong transaction riêng, dưới khoá dòng: danh sách PENDING
 * đọc lúc đầu có thể đã cũ — người dùng gửi đúng tệp đó vào tin giữa chừng thì
 * job từng xoá mất object rồi ghi DELETED đè lên ATTACHED, và tin trỏ vào tệp không
 * còn (rà soát DB 2026-09-26). Gửi tin cũng khoá cùng dòng
 * ({@link AttachmentRepository#findForUpdateByIdAndUploaderId}), nên hai bên xếp hàng.
 */
@Component
public class AttachmentGcJob {

    private static final Logger log = LoggerFactory.getLogger(AttachmentGcJob.class);

    private final AttachmentRepository attachmentRepo;
    private final StorageClient storage;
    private final Duration orphanTtl;
    private final TransactionTemplate perOrphanTransaction;

    public AttachmentGcJob(AttachmentRepository attachmentRepo,
                           StorageClient storage,
                           AppProperties props,
                           PlatformTransactionManager transactionManager) {
        this.attachmentRepo = attachmentRepo;
        this.storage = storage;
        this.orphanTtl = Duration.ofHours(props.attachment().orphanHours());
        this.perOrphanTransaction = new TransactionTemplate(transactionManager);
    }

    @Scheduled(cron = "${app.attachment.gc-cron:0 30 2 * * *}")
    public void cleanup() {
        Instant cutoff = Instant.now().minus(orphanTtl);
        List<AttachmentEntity> orphans = attachmentRepo
                .findAllByStatusAndCreatedAtBefore(AttachmentEntity.Status.PENDING, cutoff);
        if (orphans.isEmpty()) {
            return;
        }

        log.info("Bắt đầu dọn file mồ côi: tìm thấy {} attachment PENDING quá hạn {}h",
                orphans.size(), orphanTtl.toHours());

        int cleaned = 0;
        for (AttachmentEntity orphan : orphans) {
            try {
                Boolean removed = perOrphanTransaction.execute(status -> removeIfStillOrphan(orphan.getId()));
                if (Boolean.TRUE.equals(removed)) {
                    cleaned++;
                }
            } catch (Exception e) {
                // Transaction rollback → giữ PENDING — chu kỳ sau retry; delete idempotent nên an toàn.
                log.error("Lỗi khi dọn attachment mồ côi id={}: {}",
                        orphan.getId(), e.getMessage(), e);
            }
        }
        log.info("Dọn file mồ côi hoàn tất: {}/{} attachment đã xoá", cleaned, orphans.size());
    }

    /** @return {@code false} khi tệp vừa được gắn vào tin (hoặc đã biến mất) — bỏ qua, không xoá. */
    private boolean removeIfStillOrphan(String attachmentId) {
        var attachment = attachmentRepo.findForUpdateById(attachmentId).orElse(null);
        if (attachment == null || attachment.getStatus() != AttachmentEntity.Status.PENDING) {
            return false;
        }
        storage.delete(attachment.getObjectKey());
        attachment.setStatus(AttachmentEntity.Status.DELETED);
        attachmentRepo.save(attachment);
        return true;
    }
}
