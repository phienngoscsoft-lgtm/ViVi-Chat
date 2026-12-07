package com.example.chat.chat.pin;

import com.example.chat.chat.dm.DmDtos;
import jakarta.validation.constraints.NotNull;

import java.util.List;

public final class PinDtos {
    private PinDtos() {}

    public record SetPinRequest(@NotNull Boolean pinned) {}

    /** Trạng thái pin của 1 message sau khi toggle. */
    public record PinStateResponse(
            String messageId,
            boolean pinned,
            String pinnedBy,
            Long pinnedAt
    ) {}

    /** Một dòng trong list pins của conversation — kèm full message data. */
    public record PinnedItem(
            String pinnedBy,
            long pinnedAt,
            DmDtos.MessagePayload message
    ) {}

    public record PinsResponse(List<PinnedItem> items) {}

    /**
     * Feature 025 — Danh sách ghim của một nhóm.
     *
     * Khác {@link PinsResponse} của DM ở chỗ trả kèm {@code events}: lịch sử tin
     * nhắn nhóm ({@code GET /api/rooms/{id}/messages}) trả mảng thuần và KHÔNG
     * đổi được kiểu phản hồi mà không phá vỡ các bản app đã cài, nên dấu vết
     * ghim đi kèm ở đây theo cửa sổ thời gian của trang lịch sử đang tải.
     */
    public record RoomPinsResponse(List<PinnedItem> items, List<PinEventDto> events) {}

    /**
     * Event publish realtime khi pin đổi. FE dùng cho 2 việc cùng lúc:
     *   - cập nhật state banner pin (pinned/pinnedBy/pinnedAt),
     *   - chèn 1 dòng "system message" vào timeline (eventId/action/messagePreview/actorId/ts).
     */
    public record PinEvent(
            String type,
            String messageId,
            boolean pinned,
            String pinnedBy,
            Long pinnedAt,
            String eventId,
            String action,
            String actorId,
            String messagePreview,
            long ts
    ) {
        public static PinEvent set(String messageId, String pinnedBy, long pinnedAt,
                                   String eventId, String messagePreview) {
            return new PinEvent("pin", messageId, true, pinnedBy, pinnedAt,
                    eventId, "pin", pinnedBy, messagePreview, pinnedAt);
        }

        public static PinEvent unset(String messageId, String unpinnedBy, long ts,
                                     String eventId, String messagePreview) {
            return new PinEvent("pin", messageId, false, unpinnedBy, null,
                    eventId, "unpin", unpinnedBy, messagePreview, ts);
        }
    }

    /** Một entry trong log lịch sử pin/unpin — trả về cùng history. */
    public record PinEventDto(
            String id,
            String action,
            String actorId,
            String messageId,
            String messagePreview,
            long ts
    ) {
        public static PinEventDto from(MessagePinEventEntity e) {
            return new PinEventDto(
                    e.getId(),
                    e.getAction(),
                    e.getActorId(),
                    e.getMessageId(),
                    e.getMessagePreview(),
                    e.getCreatedAt().toEpochMilli()
            );
        }
    }
}
