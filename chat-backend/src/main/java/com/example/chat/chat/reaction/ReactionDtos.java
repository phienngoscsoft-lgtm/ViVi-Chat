package com.example.chat.chat.reaction;

import jakarta.validation.constraints.Size;

import java.util.List;

public final class ReactionDtos {
    private ReactionDtos() {}

    /**
     * Đặt reaction của user gọi cho message này.
     * `emoji = null` hoặc chuỗi rỗng → bỏ reaction.
     */
    public record SetReactionRequest(
            @Size(max = 16) String emoji
    ) {}

    /** Một dòng reaction của một user cụ thể trên message. */
    public record ReactionView(
            String userId,
            String emoji,
            long ts
    ) {}

    /** Trả về sau khi toggle: snapshot reactions hiện tại của message. */
    public record ReactionsResponse(
            String messageId,
            List<ReactionView> reactions
    ) {}

    /**
     * Payload publish lên Centrifugo khi reaction đổi.
     * `type` = "reaction" để client phân biệt với event message thông thường.
     * `emoji = null` nghĩa là user đã bỏ reaction.
     */
    public record ReactionEvent(
            String type,
            String messageId,
            String userId,
            String emoji,
            long ts
    ) {
        public static ReactionEvent of(String messageId, String userId, String emoji, long ts) {
            return new ReactionEvent("reaction", messageId, userId, emoji, ts);
        }
    }
}
