package com.example.chat.chat.conversation;

/**
 * Hai con số chưa đọc mà một push mang theo cho người nhận — xem
 * {@link ConversationSummaryRepository#unreadBadgeCountsFor}.
 */
public interface UnreadBadgeCounts {

    /** Tổng tin chưa đọc của người nhận: số đặt lên icon app. */
    int getTotal();

    /**
     * Tin chưa đọc của riêng hội thoại mà push nói tới: số gắn vào thông báo của hội
     * thoại đó. 0 khi push không gắn với hội thoại nào, hoặc hội thoại đang tắt thông báo.
     */
    int getInConversation();
}
