package com.example.chat.chat.typing;

/**
 * Feature 004 — Typing Indicator.
 *
 * Tập hợp các bản ghi (record) dùng cho luồng typing. Endpoint không nhận
 * body từ client; tất cả thông tin (userId, ts) đều do server quyết định
 * trước khi publish — chống giả mạo (xem research.md R2).
 */
public final class TypingDtos {

    private TypingDtos() {}

    /**
     * Payload phát qua Centrifugo kênh {@code typing:dm:{minId}_{maxId}}.
     * Field {@code type="typing"} là hằng số để client fan-out theo cùng
     * cách đang dùng cho {@code message}, {@code reaction}, {@code pin}, …
     */
    public record TypingEventPayload(String type, String userId, long ts) {

        public static TypingEventPayload of(String userId, long ts) {
            return new TypingEventPayload("typing", userId, ts);
        }
    }

    /**
     * Payload phát qua kênh hệ thống {@code system:{userId}} của người nhận.
     * Dùng cho conversations list — client B subscribe 1 kênh duy nhất là
     * có thể nhận signal "đang gõ" của mọi DM mình tham gia, biết chính xác
     * DM nào nhờ field {@code dmKey}.
     */
    public record SystemTypingEventPayload(String type, String userId, String dmKey, long ts) {

        public static SystemTypingEventPayload of(String userId, String dmKey, long ts) {
            return new SystemTypingEventPayload("typing", userId, dmKey, ts);
        }
    }

    /**
     * Payload phát qua kênh {@code system:{memberId}} của từng thành viên nhóm
     * (trừ người gõ). Dùng cho conversations list biết nhóm {@code conversationId}
     * đang có người soạn — thành viên không mở nhóm chỉ subscribe kênh system
     * cá nhân, không subscribe {@code typing:room:*}.
     */
    public record SystemRoomTypingEventPayload(String type, String userId, String conversationId, long ts) {

        public static SystemRoomTypingEventPayload of(String userId, String conversationId, long ts) {
            return new SystemRoomTypingEventPayload("typing", userId, conversationId, ts);
        }
    }
}
