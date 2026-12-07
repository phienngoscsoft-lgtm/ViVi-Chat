package com.example.chat.common.realtime;

import java.time.Instant;
import java.util.List;
import java.util.Map;

/**
 * Helper build payload cho các event realtime đi qua kênh cá nhân {@code system:<userId>}.
 *
 * <p>Kênh {@code system:*} là kênh mà mỗi user LUÔN subscribe, kể cả khi chưa mở/chưa
 * subscribe kênh {@code chat:dm:*} / {@code chat:room:*} của một cuộc trò chuyện. Event
 * {@code message.notify} tận dụng điều này để báo cho người nhận về TIN NHẮN ĐẦU TIÊN của
 * một cuộc trò chuyện mới — thời điểm họ chưa kịp subscribe kênh chat nên sẽ lỡ tin qua
 * đường realtime thường. Payload mang đủ thông tin để client hiển thị thông báo in-app
 * (âm thanh / banner / badge) mà không phải chờ đồng bộ lại danh sách.
 */
public final class RealtimeEvents {
    public static final String TYPE_MESSAGE_NOTIFY = "message.notify";

    /** Feature 029 — cấu hình nhóm vừa đổi; đi trên kênh {@code chat:room:<id>}. */
    public static final String TYPE_ROOM_SETTINGS_UPDATED = "room.settings.updated";

    /** Feature 037 — có yêu cầu tham gia mới; đi trên kênh {@code chat:room:<id>}. */
    public static final String TYPE_JOIN_REQUEST_CREATED = "room.join_request.created";

    /** Feature 037 — một yêu cầu rời hàng chờ (duyệt/từ chối/huỷ); kênh {@code chat:room:<id>}. */
    public static final String TYPE_JOIN_REQUEST_RESOLVED = "room.join_request.resolved";

    private RealtimeEvents() {}

    /**
     * Feature 029 — Payload báo cấu hình nhóm vừa đổi.
     *
     * <p>Mang <b>toàn bộ</b> các cờ ở giá trị mới nhất, không phải phần thay đổi
     * (research.md QĐ-E). Payload delta buộc client giữ trạng thái đúng và áp
     * thay đổi theo thứ tự — lỡ một sự kiện là lệch vĩnh viễn mà client không có
     * cách nào biết. Bộ đầy đủ thì mỗi sự kiện là một lần đồng bộ hoàn chỉnh.
     */
    public static Map<String, Object> roomSettingsUpdated(String conversationId,
                                                          Map<String, Boolean> settings) {
        return Map.of(
                "type", TYPE_ROOM_SETTINGS_UPDATED,
                "conversationId", conversationId,
                "settings", settings,
                "at", Instant.now().toEpochMilli()
        );
    }

    /**
     * Feature 037 — Payload báo có yêu cầu tham gia mới.
     *
     * <p>Chỉ đi trên kênh nhóm, tức chỉ thành viên nhận được: người được đề xuất
     * chưa phải thành viên nên không nghe được gì cho tới lúc được duyệt (FR-011).
     */
    public static Map<String, Object> joinRequestCreated(String roomId, String userId,
                                                         String requestedBy) {
        return Map.of(
                "type", TYPE_JOIN_REQUEST_CREATED,
                "roomId", roomId,
                "userId", userId,
                "requestedBy", requestedBy,
                "at", Instant.now().toEpochMilli()
        );
    }

    /**
     * Feature 037 — Payload báo một yêu cầu đã rời hàng chờ.
     *
     * @param outcome {@code approved} | {@code rejected} | {@code cancelled}
     */
    public static Map<String, Object> joinRequestResolved(String roomId, String userId,
                                                          String outcome) {
        return Map.of(
                "type", TYPE_JOIN_REQUEST_RESOLVED,
                "roomId", roomId,
                "userId", userId,
                "outcome", outcome,
                "at", Instant.now().toEpochMilli()
        );
    }

    /**
     * Payload báo có tin nhắn mới cho một người nhận chưa subscribe kênh chat tương ứng.
     * {@code text} để nguyên (raw); client tự quyết định hiển thị preview hay generic tuỳ
     * cài đặt riêng, và tự map snippet cho tin media theo {@code contentType}.
     *
     * {@code attachmentName} là tên file gốc (chỉ có với tin dạng {@code file}); client
     * dùng để hiện tên file thay cho nhãn "[Tài liệu]" trong thông báo. Rỗng khi không có.
     */
    public static Map<String, Object> messageNotify(String conversationId, boolean isRoom,
                                                    String from, String senderName,
                                                    String messageId, String contentType,
                                                    String text, String attachmentName) {
        return messageNotify(conversationId, isRoom, from, senderName, messageId,
                contentType, text, attachmentName, List.of(), false);
    }

    /**
     * Như trên, kèm người được nhắc trong tin nhóm. {@code text} ở đây là bản đã dịch
     * {@code <@userId>} thành tên, nên client không được tự dò tên trong text để biết
     * mình có bị nhắc không — hai thành viên trùng tên sẽ cùng bị báo nhắc.
     */
    public static Map<String, Object> messageNotify(String conversationId, boolean isRoom,
                                                    String from, String senderName,
                                                    String messageId, String contentType,
                                                    String text, String attachmentName,
                                                    List<String> mentionedUserIds,
                                                    boolean mentionsAll) {
        return Map.ofEntries(
                Map.entry("type", TYPE_MESSAGE_NOTIFY),
                Map.entry("conversationId", conversationId),
                Map.entry("isRoom", isRoom),
                Map.entry("from", from),
                Map.entry("senderName", senderName == null ? "" : senderName),
                Map.entry("messageId", messageId == null ? "" : messageId),
                Map.entry("contentType", contentType == null ? "" : contentType),
                Map.entry("text", text == null ? "" : text),
                Map.entry("attachmentName", attachmentName == null ? "" : attachmentName),
                Map.entry("mentionedUserIds",
                        mentionedUserIds == null ? List.of() : List.copyOf(mentionedUserIds)),
                Map.entry("mentionsAll", mentionsAll),
                Map.entry("at", Instant.now().toEpochMilli())
        );
    }
}
