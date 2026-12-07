package com.example.chat.common.outbox;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;

/**
 * Job chạy ngầm định kỳ dọn bảng {@code outbox_events} để tránh tăng trưởng vô hạn (DB-03).
 *
 * <p>Chỉ xoá các event đã publish xong ({@code PROCESSED}) cũ hơn grace period — event
 * {@code DEAD_LETTER} được <b>giữ lại</b> làm bằng chứng lỗi, đồng thời phát cảnh báo (WARN)
 * để vận hành phát hiện và xử lý thủ công.
 */
@Component
public class OutboxGcJob {

    private static final Logger log = LoggerFactory.getLogger(OutboxGcJob.class);

    /** Cột payload là NOT NULL — JSON rỗng thay cho nội dung đã phát xong. */
    static final String SCRUBBED_PAYLOAD = "{}";

    private final OutboxEventRepository outboxEventRepo;
    private final Duration gracePeriod;
    private final Duration payloadScrubAfter;

    public OutboxGcJob(
            OutboxEventRepository outboxEventRepo,
            @Value("${app.outbox.gc.grace-period:PT168H}") Duration gracePeriod,
            @Value("${app.outbox.payload-scrub.after:PT10M}") Duration payloadScrubAfter) {
        this.outboxEventRepo = outboxEventRepo;
        this.gracePeriod = gracePeriod;
        this.payloadScrubAfter = payloadScrubAfter;
    }

    /**
     * Xoá nội dung của event đã phát xong sau {@code payloadScrubAfter}, không chờ tới lúc
     * {@link #cleanup} xoá dòng (7 ngày). Payload chứa nội dung tin — kể cả tin về sau bị
     * thu hồi — nên giữ nó 7 ngày nghĩa là mọi bản backup hằng đêm đều mang theo (rà soát
     * DB 2026-09-26). Không xoá ngay lúc PROCESSED để còn một khoảng ngắn điều tra được sự
     * kiện vừa phát. Event lỗi / DEAD_LETTER giữ nguyên payload để thử lại và điều tra.
     */
    @Scheduled(cron = "${app.outbox.payload-scrub.cron:0 */10 * * * *}")
    public void scrubProcessedPayloads() {
        try {
            Instant before = Instant.now().minus(payloadScrubAfter);
            int scrubbed = outboxEventRepo.scrubPayloadsProcessedBefore(before, SCRUBBED_PAYLOAD);
            if (scrubbed > 0) {
                log.debug("Outbox: đã xoá payload của {} event PROCESSED trước {}", scrubbed, before);
            }
        } catch (Exception e) {
            log.error("Lỗi khi xoá payload outbox_events đã phát: {}", e.getMessage(), e);
        }
    }

    @Scheduled(cron = "${app.outbox.gc.cron:0 30 3 * * *}")
    public void cleanup() {
        try {
            Instant before = Instant.now().minus(gracePeriod);
            int deleted = outboxEventRepo.deleteProcessedOlderThan(before);
            if (deleted > 0) {
                log.info("GC outbox_events: đã xoá {} event PROCESSED cũ hơn {}", deleted, before);
            }

            long deadLetterCount = outboxEventRepo.countDeadLetter();
            if (deadLetterCount > 0) {
                log.warn("GC outbox_events: còn {} event ở DEAD_LETTER cần xử lý thủ công", deadLetterCount);
            }
        } catch (Exception e) {
            log.error("Lỗi khi GC outbox_events: {}", e.getMessage(), e);
        }
    }
}
