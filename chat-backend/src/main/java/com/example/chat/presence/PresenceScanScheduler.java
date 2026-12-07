package com.example.chat.presence;

import com.example.chat.centrifugo.CentrifugoClient;
import jakarta.annotation.PostConstruct;
import jakarta.annotation.PreDestroy;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Set;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * Feature 036 — Quét Centrifugo theo chu kỳ để biết ai đang mở ứng dụng.
 *
 * <p>Cố tình KHÔNG dùng {@code @Scheduled}: toàn bộ {@code @Scheduled} của ứng
 * dụng dùng chung một pool nhỏ do Spring Boot cấp ({@code spring.task.scheduling.pool.size},
 * gồm BackgroundTaskScheduler 5s, AppointmentScheduler 30s, CallRingTimeoutJob,
 * MessageGcJob...). Việc quét gọi Centrifugo qua mạng, chen vào pool đó sẽ làm trễ
 * đường đẩy thông báo (PERF-01, FR-024).
 *
 * <p>Cũng KHÔNG khai báo bean {@code TaskScheduler} riêng: Spring Boot chỉ tạo
 * scheduler mặc định khi không có bean nào cùng kiểu, nên thêm một bean sẽ kéo
 * mọi {@code @Scheduled} khác sang luồng của presence — đúng ngược ý định. Vì
 * vậy component này tự sở hữu executor của mình.
 */
@Component
public class PresenceScanScheduler {

    private static final Logger log = LoggerFactory.getLogger(PresenceScanScheduler.class);

    private final CentrifugoClient centrifugoClient;
    private final UserPresenceRegistry registry;
    private final PresenceProperties props;

    private ScheduledExecutorService executor;

    public PresenceScanScheduler(CentrifugoClient centrifugoClient,
                                 UserPresenceRegistry registry,
                                 PresenceProperties props) {
        this.centrifugoClient = centrifugoClient;
        this.registry = registry;
        this.props = props;
    }

    @PostConstruct
    void start() {
        executor = Executors.newSingleThreadScheduledExecutor(runnable -> {
            Thread thread = new Thread(runnable, "presence-scan");
            thread.setDaemon(true);
            return thread;
        });
        executor.scheduleWithFixedDelay(
                this::scanOnlineUsers, props.scanIntervalMs(), props.scanIntervalMs(), TimeUnit.MILLISECONDS);
        log.info("Presence scan bắt đầu, chu kỳ {}ms", props.scanIntervalMs());
    }

    @PreDestroy
    void stop() {
        if (executor != null) {
            executor.shutdownNow();
        }
    }

    /**
     * Một lượt quét. Chặn luồng ở đây là vô hại vì đây là luồng riêng của
     * presence, và viết tuần tự dễ đọc hơn hẳn chuỗi toán tử reactive.
     */
    void scanOnlineUsers() {
        try {
            Set<String> onlineUserIds = centrifugoClient.onlineUserIds()
                    .block(Duration.ofSeconds(5));
            if (onlineUserIds == null) {
                return;
            }
            Instant now = Instant.now();
            registry.markOnline(onlineUserIds, now);
            registry.evictOlderThan(now.minus(Duration.ofDays(props.retentionDays())));
        } catch (Exception e) {
            // Giữ nguyên dữ liệu đã có: Centrifugo ốm một lúc không được phép
            // biến cả hệ thống thành "đã rời đi" (FR-026, SC-009).
            log.warn("Quét trạng thái hoạt động thất bại, giữ nguyên dữ liệu cũ: {}", e.getMessage());
        }
    }
}
