package com.example.chat.common.outbox;

import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import jakarta.annotation.PostConstruct;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.util.concurrent.atomic.AtomicLong;

/**
 * OBS-01 — Metric cho outbox, phơi qua {@code /actuator/prometheus}.
 *
 * <p>Trả lời câu hỏi vận hành quan trọng nhất của hệ thống realtime: <i>event có
 * đang bị tồn đọng không?</i> Số {@code PENDING} tăng dần nghĩa là đường dispatch
 * tức thì không theo kịp và người dùng đang phải chờ scheduler quét lại — độ trễ
 * nhảy từ mili-giây lên hàng phút. Đây chính là tín hiệu sớm cho PERF-01, thứ mà
 * trước đây không có cách nào phát hiện ngoài việc người dùng phàn nàn.
 *
 * <p>Giá trị được làm mới định kỳ bởi {@link #refresh()} thay vì truy vấn ngay tại
 * thời điểm scrape: gauge của Prometheus có thể bị gọi bất kỳ lúc nào và với tần
 * suất tuỳ cấu hình, không nên để mỗi lần scrape sinh ba query đếm trên bảng outbox.
 */
@Component
public class OutboxMetrics {

    /** Đủ dày để thấy xu hướng tồn đọng, đủ thưa để không tạo tải đếm đáng kể. */
    private static final long REFRESH_INTERVAL_MILLIS = 30_000;

    private final OutboxEventRepository outboxEventRepo;
    private final MeterRegistry meterRegistry;

    private final AtomicLong pendingCount = new AtomicLong();
    private final AtomicLong failedCount = new AtomicLong();
    private final AtomicLong deadLetterCount = new AtomicLong();

    public OutboxMetrics(OutboxEventRepository outboxEventRepo, MeterRegistry meterRegistry) {
        this.outboxEventRepo = outboxEventRepo;
        this.meterRegistry = meterRegistry;
    }

    @PostConstruct
    void registerGauges() {
        registerGauge("pending", pendingCount,
                "Số event chờ publish. Tăng dần = đường dispatch không theo kịp (PERF-01).");
        registerGauge("failed", failedCount,
                "Số event publish lỗi, đang chờ scheduler retry.");
        registerGauge("dead_letter", deadLetterCount,
                "Số event đã hết lượt retry — cần điều tra thủ công.");
        refresh();
    }

    private void registerGauge(String status, AtomicLong holder, String description) {
        Gauge.builder("outbox.events", holder, AtomicLong::get)
                .tag("status", status)
                .description(description)
                .register(meterRegistry);
    }

    @Scheduled(fixedDelay = REFRESH_INTERVAL_MILLIS)
    public void refresh() {
        pendingCount.set(outboxEventRepo.countByStatus("PENDING"));
        failedCount.set(outboxEventRepo.countByStatus("FAILED"));
        deadLetterCount.set(outboxEventRepo.countDeadLetter());
    }
}
