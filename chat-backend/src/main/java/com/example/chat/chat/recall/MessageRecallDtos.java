package com.example.chat.chat.recall;

import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;

import java.util.List;

/**
 * DTO cho recall flow.
 *  - RecallResponse: trả về cho HTTP caller sau khi recall thành công (idempotent).
 *  - RecallBatchRequest/Response: thu hồi nhiều tin cùng lúc (multi-select).
 *  - RecalledEvent: payload realtime publish lên kênh DM.
 */
public final class MessageRecallDtos {

    private MessageRecallDtos() {}

    public record RecallResponse(String messageId, long recalledAt) {}

    /**
     * Body cho POST batch recall. `messageIds` 1..max (service tự throw
     * BATCH_TOO_LARGE để giữ error code thống nhất, không dùng @Size cứng vì
     * giới hạn có thể đổi qua config — cùng pattern với hide-for-me batch).
     */
    public record RecallBatchRequest(
            @NotEmpty
            List<@Size(max = 40) String> messageIds
    ) {}

    /** Kết quả batch recall — trả về từng tin đã recall (thứ tự theo input). */
    public record RecallBatchResponse(List<RecallResponse> recalled) {}

    /** Event publish lên Centrifugo. type=message.recalled (FR-011, Round 2 Q2). */
    public record RecalledEvent(String type, String messageId, long recalledAt) {
        public static RecalledEvent of(String messageId, long recalledAt) {
            return new RecalledEvent("message.recalled", messageId, recalledAt);
        }
    }

    /** Event pin tự bỏ kèm khi recall tin đang được ghim (FR-013a). */
    public record PinUnpinnedByRecallEvent(
            String type,
            String messageId,
            String action,
            String reason,
            long ts
    ) {
        public static PinUnpinnedByRecallEvent of(String messageId, long ts) {
            return new PinUnpinnedByRecallEvent("pin", messageId, "unpinned", "recall", ts);
        }
    }
}
