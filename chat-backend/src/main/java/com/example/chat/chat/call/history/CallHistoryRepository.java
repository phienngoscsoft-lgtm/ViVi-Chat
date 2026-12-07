package com.example.chat.chat.call.history;

import com.example.chat.chat.call.CallEntity;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface CallHistoryRepository extends Repository<CallEntity, String> {

    /**
     * Một trang lịch sử cuộc gọi của {@code userId}, mới nhất lên đầu.
     *
     * <p>Đi từ {@code call_participants} vì đó là nơi duy nhất biết ai đã được mời,
     * kể cả khách được mời ngoài hội thoại. Cuộc gọi trước mốc "xoá lịch sử" của
     * người xem bị ẩn — cùng quy tắc với danh sách tin nhắn.
     *
     * <p>Con trỏ là cặp {@code (ring_started_at, id)} để hai cuộc gọi cùng thời điểm
     * không bị lặp hay sót giữa hai trang. {@code CAST} quanh tham số nullable vì
     * Postgres không suy được kiểu của tham số null trần.
     */
    @Query(value = """
            SELECT c.id                AS "callId",
                   c.conversation_id   AS "conversationId",
                   conv.type           AS "conversationType",
                   conv.name           AS "conversationName",
                   peer.id             AS "peerUserId",
                   peer.display_name   AS "peerDisplayName",
                   c.initiator_id      AS "initiatorId",
                   c.media_type        AS "mediaType",
                   c.outcome           AS "outcome",
                   p.state             AS "myState",
                   c.ring_started_at   AS "startedAt",
                   c.answered_at       AS "answeredAt",
                   c.ended_at          AS "endedAt"
            FROM call_participants p
            JOIN calls c ON c.id = p.call_id
            JOIN conversations conv ON conv.id = c.conversation_id
            LEFT JOIN conversation_members me
                   ON me.conversation_id = c.conversation_id AND me.user_id = p.user_id
            LEFT JOIN users peer ON conv.type = 'dm' AND peer.id = (
                   SELECT other.user_id FROM conversation_members other
                   WHERE other.conversation_id = c.conversation_id AND other.user_id <> p.user_id
                   ORDER BY other.user_id LIMIT 1)
            WHERE p.user_id = :userId
              AND c.status = 'ended'
              AND (me.history_cleared_at IS NULL OR c.ring_started_at > me.history_cleared_at)
              AND (CAST(:cursorCallId AS text) IS NULL
                   OR (c.ring_started_at, c.id) < (CAST(:cursorStartedAt AS timestamptz), CAST(:cursorCallId AS text)))
            ORDER BY c.ring_started_at DESC, c.id DESC
            LIMIT :limit
            """, nativeQuery = true)
    List<CallHistoryRow> findPageForUser(@Param("userId") String userId,
                                         @Param("cursorStartedAt") Instant cursorStartedAt,
                                         @Param("cursorCallId") String cursorCallId,
                                         @Param("limit") int limit);
}
