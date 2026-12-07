package com.example.chat.auth;

import com.example.chat.user.AccountStatusProperties;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Trả lời "phiên đăng nhập này còn sống không" đủ nhanh để hỏi trên đường đi của mọi
 * request — cùng lý do và cùng TTL với {@link com.example.chat.user.AccountStatusCache}:
 * TTL là độ trễ tối đa giữa lúc một phiên bị đá và lúc instance <i>khác</i> biết tin;
 * instance thực hiện việc đá tự {@link #invalidate(String)} nên hiệu lực là tức thì.
 *
 * <p>Khác cache trạng thái tài khoản ở chỗ số khoá không bị chặn bởi số người dùng —
 * mỗi lần đăng nhập sinh một mã phiên mới — nên
 * {@link RefreshTokenGcJob} gọi {@link #purgeExpired()} để dọn bản ghi đã quá hạn.
 */
@Component
public class LoginSessionStatusCache {

    private final Map<String, CachedStatus> statusBySessionId = new ConcurrentHashMap<>();

    private final RefreshTokenRepository refreshTokenRepository;
    private final Duration ttl;

    public LoginSessionStatusCache(RefreshTokenRepository refreshTokenRepository,
                                   AccountStatusProperties properties) {
        this.refreshTokenRepository = refreshTokenRepository;
        this.ttl = Duration.ofSeconds(Math.max(0, properties.cacheTtlSeconds()));
    }

    public LoginSessionStatus statusOf(String sessionId) {
        Instant now = Instant.now();
        CachedStatus cached = statusBySessionId.get(sessionId);
        if (cached != null && cached.expiresAt().isAfter(now)) {
            return cached.status();
        }
        LoginSessionStatus status = refreshTokenRepository.findBySessionId(sessionId)
                .map(LoginSessionStatus::of)
                .orElse(LoginSessionStatus.GONE);
        statusBySessionId.put(sessionId, new CachedStatus(status, now.plus(ttl)));
        return status;
    }

    /** Gọi sau khi đá phiên (đã commit) để thay đổi có hiệu lực không cần đợi TTL. */
    public void invalidate(String sessionId) {
        statusBySessionId.remove(sessionId);
    }

    public void purgeExpired() {
        Instant now = Instant.now();
        statusBySessionId.values().removeIf(cached -> !cached.expiresAt().isAfter(now));
    }

    private record CachedStatus(LoginSessionStatus status, Instant expiresAt) {}
}
