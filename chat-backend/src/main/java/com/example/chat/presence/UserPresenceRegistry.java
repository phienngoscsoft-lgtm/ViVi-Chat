package com.example.chat.presence;

import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Feature 036 — Sổ ghi "lần cuối còn hoạt động" của từng người dùng.
 *
 * <p>Cố tình giữ trong bộ nhớ tiến trình: backend chạy một tiến trình duy nhất
 * nên mọi máy khách đều hỏi cùng một nguồn, và mất mốc khi khởi động lại chỉ
 * làm hiển thị lùi về "Không hoạt động" chứ không gây lỗi. Xem research.md R2
 * để biết vì sao không dùng Redis.
 */
@Component
public class UserPresenceRegistry {

    private final Map<String, Instant> lastActiveByUserId = new ConcurrentHashMap<>();

    /**
     * Ghi nhận một tập người dùng đang mở ứng dụng tại thời điểm {@code at}.
     *
     * <p>Cố tình KHÔNG xoá những người vắng mặt trong tập: một lần quét thất bại
     * hoặc Centrifugo trả thiếu không được phép biến cả hệ thống thành "đã rời
     * đi" (FR-026). Người vắng mặt tự trôi ra khỏi khoảng ân hạn.
     */
    public void markOnline(Set<String> userIds, Instant at) {
        for (String userId : userIds) {
            // merge giữ bất biến "mốc chỉ tiến về phía trước": hai lần quét về
            // đích không đúng thứ tự cũng không kéo lùi được mốc đã ghi.
            lastActiveByUserId.merge(userId, at, (older, newer) -> newer.isAfter(older) ? newer : older);
        }
    }

    /** Mốc gần nhất, hoặc null nếu chưa từng ghi nhận người này. */
    public Instant lastActiveAt(String userId) {
        return lastActiveByUserId.get(userId);
    }

    /** Dọn các mục cũ hơn ngưỡng để bảng không phình vô hạn theo thời gian. */
    public void evictOlderThan(Instant threshold) {
        lastActiveByUserId.entrySet().removeIf(entry -> entry.getValue().isBefore(threshold));
    }

    /** Số mục đang giữ — phục vụ kiểm thử và quan sát vận hành. */
    public int size() {
        return lastActiveByUserId.size();
    }
}
