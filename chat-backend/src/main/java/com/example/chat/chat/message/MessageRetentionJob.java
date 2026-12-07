package com.example.chat.chat.message;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.chat.attachment.AttachmentReferenceCleaner;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.data.domain.Limit;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;

/**
 * Feature 044 — xoá vĩnh viễn tin nhắn (và tệp đính kèm không còn ai dùng) cũ hơn
 * {@code app.message.retention.days}, mỗi đêm một lần.
 *
 * <p>Khác {@link MessageGcJob} (chỉ dọn tin người dùng đã xoá/thu hồi): đây là chính
 * sách của công ty, áp lên MỌI tin quá hạn. Cùng đi qua {@link MessagePurgeService} để
 * không bao giờ để lại dữ liệu con mồ côi.
 */
@Component
public class MessageRetentionJob {

    private static final Logger log = LoggerFactory.getLogger(MessageRetentionJob.class);

    private static final Instant CURSOR_START_CREATED_AT = Instant.EPOCH;
    private static final String CURSOR_START_ID = "";

    private final MessageRepository messageRepo;
    private final MessagePurgeService purgeService;
    private final AttachmentReferenceCleaner attachmentCleaner;
    private final AuditRecorder auditRecorder;
    private final MessageRetentionProperties props;
    private final Clock clock;

    @Autowired
    public MessageRetentionJob(MessageRepository messageRepo,
                               MessagePurgeService purgeService,
                               AttachmentReferenceCleaner attachmentCleaner,
                               AuditRecorder auditRecorder,
                               MessageRetentionProperties props) {
        this(messageRepo, purgeService, attachmentCleaner, auditRecorder, props, Clock.systemUTC());
    }

    /** Cho test cố định "bây giờ". */
    MessageRetentionJob(MessageRepository messageRepo,
                        MessagePurgeService purgeService,
                        AttachmentReferenceCleaner attachmentCleaner,
                        AuditRecorder auditRecorder,
                        MessageRetentionProperties props,
                        Clock clock) {
        this.messageRepo = messageRepo;
        this.purgeService = purgeService;
        this.attachmentCleaner = attachmentCleaner;
        this.auditRecorder = auditRecorder;
        this.props = props;
        this.clock = clock;
    }

    @Scheduled(cron = "${app.message.retention.cron:0 15 2 * * *}")
    public void deleteExpiredMessages() {
        if (!props.enabled()) {
            return;
        }
        Instant before = Instant.now(clock).minus(Duration.ofDays(props.days()));
        int purged = purgeBatchesCreatedBefore(before);
        if (purged > 0) {
            log.info("Chính sách lưu giữ: đã xoá {} tin cũ hơn {} ngày", purged, props.days());
            auditRecorder.record(AuditEntry.systemAction(AuditAction.MESSAGES_EXPIRED,
                    "Đã xoá " + purged + " tin nhắn cũ hơn " + props.days() + " ngày"));
        }
    }

    private int purgeBatchesCreatedBefore(Instant before) {
        Instant afterCreatedAt = CURSOR_START_CREATED_AT;
        String afterId = CURSOR_START_ID;
        int purged = 0;
        List<MessageEntity> batch;
        do {
            int remaining = props.maxPerRun() - purged;
            batch = messageRepo.findCreatedBefore(before, afterCreatedAt, afterId,
                    Limit.of(Math.min(props.batchSize(), remaining)));
            for (MessageEntity msg : batch) {
                if (purge(msg)) {
                    purged++;
                }
            }
            if (!batch.isEmpty()) {
                MessageEntity last = batch.get(batch.size() - 1);
                afterCreatedAt = last.getCreatedAt();
                afterId = last.getId();
            }
        } while (batch.size() == props.batchSize() && purged < props.maxPerRun());
        return purged;
    }

    /** @return {@code true} nếu đã xoá; lỗi được log và để đêm sau thử lại. */
    private boolean purge(MessageEntity msg) {
        try {
            attachmentCleaner.cleanupAttachmentOf(msg);
            purgeService.purge(msg.getId(), msg.getCreatedAt());
            return true;
        } catch (Exception e) {
            log.error("Không xoá được tin quá hạn giữ id={}: {}", msg.getId(), e.getMessage(), e);
            return false;
        }
    }
}
