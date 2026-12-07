package com.example.chat.presence;

import java.time.Instant;
import java.util.List;

/**
 * Feature 036 — Giao kèo dữ liệu cho {@code GET /api/presence}.
 * Xem specs/036-presence-status-sync/contracts/presence-api.yaml.
 */
public final class PresenceDtos {

    private PresenceDtos() {
    }

    /**
     * {@code lastActiveAt} null nghĩa là "không có dữ liệu" — cố tình dùng chung
     * cho cả người chưa từng hoạt động lẫn người mà bên hỏi không có quyền xem.
     * Phân biệt được hai trường hợp này chính là kênh rò rỉ mà FR-022 chặn.
     */
    public record UserPresenceDto(String userId, boolean online, Instant lastActiveAt) {

        public static UserPresenceDto unknown(String userId) {
            return new UserPresenceDto(userId, false, null);
        }
    }

    /**
     * {@code serverTime} để máy khách bù lệch đồng hồ khi tính "Truy cập N phút
     * trước" — đồng hồ thiết bị sai vài phút là chuyện thường (FR-010).
     */
    public record PresenceListResponse(List<UserPresenceDto> items, Instant serverTime) {
    }
}
