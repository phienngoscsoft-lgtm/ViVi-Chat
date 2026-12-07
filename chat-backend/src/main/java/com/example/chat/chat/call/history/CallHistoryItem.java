package com.example.chat.chat.call.history;

import com.example.chat.chat.call.CallEntity;
import com.example.chat.chat.call.CallParticipantEntity;
import com.example.chat.chat.conversation.ConversationEntity;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

/**
 * Một dòng của tab "Cuộc gọi" (kiểu Viber), đã quy về góc nhìn người xem: gọi đi hay
 * gọi đến, và kết cục với chính họ — cùng một cuộc gọi là "đã nghe" với người này
 * nhưng "nhỡ" với người khác trong nhóm.
 *
 * @param title           tên người kia (DM) hoặc tên nhóm; null nếu nhóm chưa đặt tên
 * @param peerUserId      người kia trong DM — để app lấy avatar và gọi lại; null với nhóm
 * @param durationSeconds chỉ có khi cuộc gọi đã được nghe
 */
public record CallHistoryItem(
        String callId,
        String conversationId,
        String conversationType,
        String title,
        String peerUserId,
        String mediaType,
        Direction direction,
        Result result,
        Instant startedAt,
        Integer durationSeconds
) {

    public enum Direction { OUTGOING, INCOMING }

    public enum Result {
        /** Đã nói chuyện. */
        ANSWERED,
        /** Gọi đến mà mình không nghe — hiện màu đỏ. */
        MISSED,
        /** Gọi đến mà mình bấm từ chối. */
        DECLINED,
        /** Mình gọi đi nhưng không ai nghe (nhỡ, bận, bị từ chối). */
        NOT_ANSWERED,
        /** Mình gọi đi rồi tự huỷ khi đang đổ chuông. */
        CANCELLED
    }

    /** Người nhận cuộc gọi chỉ "đã nghe" khi từng vào phòng — LEFT chỉ đến từ JOINED. */
    private static final List<String> ANSWERED_STATES =
            List.of(CallParticipantEntity.STATE_JOINED, CallParticipantEntity.STATE_LEFT);

    static CallHistoryItem of(CallHistoryRow row, String viewerId) {
        boolean outgoing = viewerId.equals(row.getInitiatorId());
        Result result = outgoing ? outgoingResult(row) : incomingResult(row);
        Integer duration = result == Result.ANSWERED ? durationSeconds(row) : null;
        return new CallHistoryItem(row.getCallId(), row.getConversationId(), row.getConversationType(),
                titleOf(row), row.getPeerUserId(), row.getMediaType(),
                outgoing ? Direction.OUTGOING : Direction.INCOMING, result, row.getStartedAt(), duration);
    }

    private static Result outgoingResult(CallHistoryRow row) {
        if (row.getAnsweredAt() != null) {
            return Result.ANSWERED;
        }
        return CallEntity.OUTCOME_CANCELLED.equals(row.getOutcome()) ? Result.CANCELLED : Result.NOT_ANSWERED;
    }

    private static Result incomingResult(CallHistoryRow row) {
        if (ANSWERED_STATES.contains(row.getMyState())) {
            return Result.ANSWERED;
        }
        return CallParticipantEntity.STATE_DECLINED.equals(row.getMyState()) ? Result.DECLINED : Result.MISSED;
    }

    private static Integer durationSeconds(CallHistoryRow row) {
        if (row.getAnsweredAt() == null || row.getEndedAt() == null) {
            return null;
        }
        return (int) Duration.between(row.getAnsweredAt(), row.getEndedAt()).toSeconds();
    }

    private static String titleOf(CallHistoryRow row) {
        return ConversationEntity.TYPE_DM.equals(row.getConversationType())
                ? row.getPeerDisplayName()
                : row.getConversationName();
    }
}
