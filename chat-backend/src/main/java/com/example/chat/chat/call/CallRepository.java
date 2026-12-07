package com.example.chat.chat.call;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

@Repository
public interface CallRepository extends JpaRepository<CallEntity, String> {

    /** Cuộc gọi đang sống (ringing/active) của một hội thoại — tối đa 1 nhờ partial unique index. */
    @Query("""
            SELECT c FROM CallEntity c
            WHERE c.conversationId = :conversationId AND c.status IN ('ringing', 'active')
            """)
    Optional<CallEntity> findLiveByConversationId(@Param("conversationId") String conversationId);

    /** Cuộc gọi đổ chuông quá hạn — đầu vào của job timeout (FR-005). */
    @Query("""
            SELECT c FROM CallEntity c
            WHERE c.status = 'ringing' AND c.ringStartedAt < :deadline
            """)
    List<CallEntity> findRingingStartedBefore(@Param("deadline") Instant deadline);

    /**
     * Atomic claim chuyển cuộc gọi sang ENDED — trả 1 nếu luồng này thắng,
     * 0 nếu luồng khác đã chốt trước. REST leave/cancel và webhook LiveKit
     * bắn gần đồng thời; UPDATE có điều kiện đảm bảo đúng một luồng chèn
     * tin nhắn lịch sử (FR-007), guard đọc-rồi-ghi thường không đủ.
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Transactional
    @Query("""
            UPDATE CallEntity c
            SET c.status = 'ended', c.outcome = :outcome, c.endedAt = :endedAt
            WHERE c.id = :id AND c.status IN ('ringing', 'active')
            """)
    int markEnded(@Param("id") String id,
                  @Param("outcome") String outcome,
                  @Param("endedAt") Instant endedAt);

    /**
     * Atomic RINGING → ACTIVE khi người được gọi nhấc máy — trả 1 nếu chuyển được,
     * 0 nếu cuộc gọi đã không còn đổ chuông (người khác nhấc trước, hoặc vừa kết
     * thúc). Cặp với {@link #markEnded}: lưu cả dòng bằng bản đọc ở đầu request
     * từng hồi sinh cuộc gọi vừa bị huỷ thành ACTIVE (rà soát DB 2026-09-26).
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Transactional
    @Query("""
            UPDATE CallEntity c
            SET c.status = 'active', c.answeredAt = :answeredAt
            WHERE c.id = :id AND c.status = 'ringing'
            """)
    int markAnswered(@Param("id") String id, @Param("answeredAt") Instant answeredAt);
}
