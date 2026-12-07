package com.example.chat.health;

import com.example.chat.centrifugo.CentrifugoClient;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.util.concurrent.atomic.AtomicReference;

/**
 * Tự kiểm tra các thành phần máy chủ phụ thuộc vào: cơ sở dữ liệu và máy chủ
 * realtime.
 *
 * <p>Endpoint sức khoẻ là thứ ứng dụng khách gọi mỗi khi nghi ngờ mất kết nối,
 * nên nó phải rẻ và không bao giờ trở thành thứ làm sập máy chủ khi hàng nghìn
 * máy cùng hỏi. Vì vậy kết quả được giữ lại trong {@link #CACHE_TTL}: trong cửa
 * sổ đó mọi lời gọi dùng chung một lần đo.
 */
@Service
public class ServerHealthService {
    
    private static final Logger log = LoggerFactory.getLogger(ServerHealthService.class);

    /** Đủ ngắn để phản ánh sự cố gần như tức thời, đủ dài để chịu được bão yêu cầu. */
    static final Duration CACHE_TTL = Duration.ofSeconds(3);

    private static final String SERVICE_NAME = "chat-backend";

    private final JdbcTemplate jdbcTemplate;
    private final CentrifugoClient centrifugoClient;

    private final AtomicReference<CachedHealth> cached = new AtomicReference<>();

    public ServerHealthService(JdbcTemplate jdbcTemplate, CentrifugoClient centrifugoClient) {
        this.jdbcTemplate = jdbcTemplate;
        this.centrifugoClient = centrifugoClient;
    }

    public ServerHealthResponse currentHealth() {
        var snapshot = cached.get();
        long now = System.currentTimeMillis();
        if (snapshot != null && now - snapshot.measuredAtMs() < CACHE_TTL.toMillis()) {
            return snapshot.health();
        }

        var health = ServerHealthResponse.of(SERVICE_NAME, isDatabaseUp(), isRealtimeUp());
        cached.set(new CachedHealth(health, now));
        return health;
    }

    private boolean isDatabaseUp() {
        try {
            jdbcTemplate.queryForObject("SELECT 1", Integer.class);
            return true;
        } catch (Exception e) {
            log.warn("[HEALTH] Cơ sở dữ liệu không phản hồi: {}", e.getMessage());
            return false;
        }
    }

    private boolean isRealtimeUp() {
        try {
            return Boolean.TRUE.equals(centrifugoClient.isReachable().block(CACHE_TTL));
        } catch (Exception e) {
            log.warn("[HEALTH] Máy chủ realtime không phản hồi: {}", e.getMessage());
            return false;
        }
    }

    private record CachedHealth(ServerHealthResponse health, long measuredAtMs) {}
}
