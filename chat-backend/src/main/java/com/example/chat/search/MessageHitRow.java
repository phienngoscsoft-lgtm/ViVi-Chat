package com.example.chat.search;

/**
 * Projection cho native query tìm tin nhắn DM khớp text. Một row đại diện một hit
 * — đã chứa đủ peer info để render trên client mà không cần thêm round-trip.
 */
public interface MessageHitRow {
    String getMessageId();
    String getConversationId();
    String getPeerId();
    String getPeerUsername();
    String getPeerDisplayName();
    /** base_key avatar của peer — null nếu peer chưa đặt avatar. */
    String getPeerAvatarBaseKey();
    /** MIME avatar của peer — luôn đi cặp với {@link #getPeerAvatarBaseKey()}. */
    String getPeerAvatarMime();
    String getSenderId();
    String getSenderDisplayName();
    String getSnippet();
    Long getTs();
}
