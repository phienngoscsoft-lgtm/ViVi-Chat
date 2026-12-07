package com.example.chat.audit;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;

/**
 * Dọn nhật ký kiểm toán quá hạn giữ, mỗi ngày một lần (FR-007). Chạy trên nhiều
 * instance cùng lúc cũng không sao — DELETE theo mốc thời gian là idempotent.
 */
@Component
public class AuditRetentionJob {

    private static final Logger log = LoggerFactory.getLogger(AuditRetentionJob.class);

    private final AuditEventRepository events;
    private final AuditProperties props;
    private final Clock clock;

    @Autowired
    public AuditRetentionJob(AuditEventRepository events, AuditProperties props) {
        this(events, props, Clock.systemUTC());
    }

    /** Cho test cố định "bây giờ". */
    AuditRetentionJob(AuditEventRepository events, AuditProperties props, Clock clock) {
        this.events = events;
        this.props = props;
        this.clock = clock;
    }

    @Scheduled(cron = "${app.audit.cleanup-cron:0 30 3 * * *}")
    public void deleteExpiredEvents() {
        Instant cutoff = Instant.now(clock).minus(Duration.ofDays(props.retentionDays()));
        int deleted = events.deleteOlderThan(cutoff);
        if (deleted > 0) {
            log.info("Đã dọn {} dòng nhật ký kiểm toán cũ hơn {} ngày", deleted, props.retentionDays());
        }
    }
}
