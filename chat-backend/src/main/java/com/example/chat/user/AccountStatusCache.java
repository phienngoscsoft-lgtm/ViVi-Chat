package com.example.chat.user;

import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Trả lời "tài khoản này có còn được dùng app không" đủ nhanh để hỏi trên đường đi
 * của <b>mọi</b> request.
 *
 * <p>Lý do tồn tại: access token là JWT tự chứng thực, không tra cứu gì lúc xác
 * thực — nên khoá tài khoản (hay thu hồi phiên sau khi đặt lại mật khẩu) xong,
 * token đã phát vẫn dùng được tới hết TTL (cấu hình thật đang là 7 ngày).
 * {@link com.example.chat.auth.AccountStatusEnforcementFilter} lấp khoảng đó bằng
 * cách hỏi lớp này mỗi request; cache giữ cho câu hỏi ấy không biến thành một lượt
 * truy vấn DB cho mỗi lời gọi API.
 *
 * <p>TTL ({@link AccountStatusProperties}) là độ trễ tối đa chấp nhận được giữa lúc
 * admin bấm khoá (hoặc đặt lại mật khẩu) và lúc người dùng bị chặn — hai thao tác ấy
 * gọi {@link #invalidate(String)} nên trong một tiến trình hiệu lực là tức thì; TTL
 * chỉ còn là cận trên cho trường hợp chạy nhiều instance, khi instance khác chưa
 * biết tin.
 */
@Component
public class AccountStatusCache {

    /**
     * Một bản ghi cho mỗi user còn hoạt động gần đây — vài chục byte, và số user
     * của một hệ thống nội bộ là hữu hạn nên không cần trần cứng như cache GIF.
     */
    private final Map<String, CachedStatus> statusByUserId = new ConcurrentHashMap<>();

    private final UserJpaRepository userJpa;
    private final Duration ttl;

    public AccountStatusCache(UserJpaRepository userJpa, AccountStatusProperties properties) {
        this.userJpa = userJpa;
        this.ttl = Duration.ofSeconds(Math.max(0, properties.cacheTtlSeconds()));
    }

    /** {@link AccountStatus#ACTIVE} cho cả user không tồn tại — "không tìm thấy" là việc của tầng nghiệp vụ. */
    public AccountStatus statusOf(String userId) {
        if (userId == null || userId.isBlank()) return AccountStatus.ACTIVE;

        Instant now = Instant.now();
        CachedStatus cached = statusByUserId.get(userId);
        if (cached != null && cached.expiresAt().isAfter(now)) {
            return cached.status();
        }
        AccountStatus status = userJpa.findAccountStatus(userId).orElse(AccountStatus.ACTIVE);
        statusByUserId.put(userId, new CachedStatus(status, now.plus(ttl)));
        return status;
    }

    /** Lối tắt cho những nơi chỉ quan tâm tới cờ khoá (chặn push, chặn nhắn tin). */
    public boolean isDeactivated(String userId) {
        return statusOf(userId).deactivated();
    }

    /** Gọi ngay sau khi khoá, mở khoá hoặc thu hồi phiên để thay đổi có hiệu lực không cần đợi TTL. */
    public void invalidate(String userId) {
        if (userId != null) statusByUserId.remove(userId);
    }

    int size() {
        return statusByUserId.size();
    }

    private record CachedStatus(AccountStatus status, Instant expiresAt) {}
}
