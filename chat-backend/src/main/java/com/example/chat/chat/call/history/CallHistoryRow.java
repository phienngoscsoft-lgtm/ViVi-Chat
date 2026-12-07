package com.example.chat.chat.call.history;

import java.time.Instant;

/** Một dòng lịch sử cuộc gọi nhìn từ phía một người (projection của truy vấn native). */
public interface CallHistoryRow {
    String getCallId();
    String getConversationId();
    String getConversationType();
    String getConversationName();
    String getPeerUserId();
    String getPeerDisplayName();
    String getInitiatorId();
    String getMediaType();
    String getOutcome();
    String getMyState();
    Instant getStartedAt();
    Instant getAnsweredAt();
    Instant getEndedAt();
}
