package com.example.chat.chat.conversation;

import java.time.Instant;

/**
 * Interface projection cho native query lấy thông tin tóm tắt một cuộc DM:
 * id hội thoại, peer info, tin nhắn cuối (chưa bị xoá), trạng thái pin/mute
 * của viewer (Feature 013). Spring Data tự bind tên cột (camelCase alias)
 * → getter.
 */
public interface ConversationSummaryRow {
    String getConversationId();
    /** Feature 014 — "dm" hoặc "room". */
    String getType();
    String getPeerId();
    String getPeerUsername();
    String getPeerDisplayName();
    /** Feature 014 — Tên nhóm (ROOM); null cho DM. */
    String getName();
    /** Feature 014 — Avatar nhóm; null cho DM (và phase 1 luôn null).
     *  Feature 015 — Không dùng nữa; thay bằng {@link #getAvatarBaseKey()}. */
    String getAvatarUrl();
    /** Feature 015 — Avatar base_key của DM-peer hoặc room (tuỳ type). */
    String getAvatarBaseKey();
    /** Feature 015 — Avatar mime của DM-peer hoặc room. */
    String getAvatarMime();
    /** Feature 014 — Số thành viên nhóm (ROOM); null cho DM. */
    Integer getMemberCount();
    /** Feature 014 — Tên hiển thị người gửi tin cuối (ROOM); null cho DM. */
    String getLastMessageSenderDisplayName();
    String getLastMessageId();
    String getLastMessageSenderId();
    String getLastMessageText();
    /** Loại nội dung tin cuối ("text", "image", "sticker", "contact"...) để
     *  client dựng nhãn preview khi text rỗng (vd "[Sticker]"). */
    String getLastMessageContentType();
    Long getLastMessageTs();
    /** Thời điểm tin cuối bị thu hồi; null nếu chưa thu hồi. Client cần cờ này
     *  vì tin đã thu hồi có `text` rỗng nhưng `content_type` vẫn là loại gốc —
     *  thiếu nó thì preview hiện "[Hình ảnh]" cho tin đã thu hồi. */
    Instant getLastMessageRecalledAt();
    /** Feature 013 — Thời điểm viewer pin conversation; null nếu không pin. */
    Instant getPinnedAt();
    /** Feature 013 — Thời điểm mute hết hiệu lực; null nếu không mute. */
    Instant getMutedUntil();
    /** Feature 028 — id thẻ phân loại viewer gán cho hội thoại; null nếu chưa gán. */
    String getAssignedTagId();
    /** Trạng thái đã chuyển sang mục Khác đối với viewer. */
    Boolean getIsMovedToKhac();
    /** Số tin nhắn chưa đọc đối với viewerId hiện tại. */
    Integer getUnreadCount();
}
