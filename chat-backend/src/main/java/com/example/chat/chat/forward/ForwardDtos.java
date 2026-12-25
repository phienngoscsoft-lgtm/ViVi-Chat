package com.example.chat.chat.forward;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;

import java.util.List;

public final class ForwardDtos {
    private ForwardDtos() {}

    /**
     * Request forward. Caller chuyển tiếp `messageIds[]` tới người nhận là các
     * user DM (`recipientUserIds[]`) và/hoặc các nhóm (`recipientRoomIds[]`).
     *
     * Ít nhất một trong hai danh sách người nhận phải không rỗng — service throw
     * NO_RECIPIENTS nếu cả hai rỗng. Giới hạn số lượng do service tự throw
     * BATCH_TOO_LARGE (không dùng @Size cứng để giữ error code thống nhất + cho
     * phép đổi qua config).
     *
     * `includeCaption` chỉ tác động lên lời nhắn đi kèm tệp đính kèm; tin chỉ có
     * chữ luôn được gửi nguyên văn.
     */
    public record ForwardRequest(
            @NotEmpty
            List<@Size(max = 40) String> messageIds,
            List<@Size(max = 40) String> recipientUserIds,
            List<@Size(max = 40) String> recipientRoomIds,
            @NotBlank @Size(max = 64) String clientBatchId,
            Boolean includeCaption
    ) {
        /** Non-null accessor: JSON thiếu field → list rỗng, service xử lý thống nhất. */
        public List<String> recipientUserIds() {
            return recipientUserIds == null ? List.of() : recipientUserIds;
        }

        /** Non-null accessor cho danh sách nhóm nhận. */
        public List<String> recipientRoomIds() {
            return recipientRoomIds == null ? List.of() : recipientRoomIds;
        }

        /** App cũ không gửi field này → giữ hành vi cũ là chuyển tiếp kèm lời nhắn. */
        public Boolean includeCaption() {
            return includeCaption == null || includeCaption;
        }
    }

    /** Response trả về sau khi atomic create xong. `batchId` server-generated. */
    public record ForwardResponse(String batchId, List<ForwardedMessageEntry> created) {}

    public record ForwardedMessageEntry(
            String messageId,
            String recipientUserId,
            String conversationId,
            String forwardedFromMessageId
    ) {}
}
