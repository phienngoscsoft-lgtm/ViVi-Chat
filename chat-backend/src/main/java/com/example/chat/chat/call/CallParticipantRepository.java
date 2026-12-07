package com.example.chat.chat.call;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.util.List;

@Repository
public interface CallParticipantRepository
        extends JpaRepository<CallParticipantEntity, CallParticipantEntity.Key> {

    List<CallParticipantEntity> findByKeyCallId(String callId);

    /**
     * Busy-check theo tài khoản (FR-008): user bận ⇔ đã joined trong một cuộc
     * gọi đang sống, hoặc là initiator của cuộc gọi đang đổ chuông.
     */
    @Query("""
            SELECT COUNT(p) > 0 FROM CallParticipantEntity p JOIN CallEntity c ON p.key.callId = c.id
            WHERE p.key.userId = :userId
              AND c.status IN ('ringing', 'active')
              AND (p.state = 'joined' OR (c.status = 'ringing' AND c.initiatorId = :userId))
            """)
    boolean isUserBusy(@Param("userId") String userId);

    long countByKeyCallIdAndState(String callId, String state);

    /** Participant rớt kết nối quá grace — job quét coi như rời hẳn (FR-012). */
    @Query("""
            SELECT p FROM CallParticipantEntity p JOIN CallEntity c ON p.key.callId = c.id
            WHERE c.status = 'active' AND p.state = 'joined' AND p.disconnectedAt < :deadline
            """)
    List<CallParticipantEntity> findDisconnectedBefore(@Param("deadline") Instant deadline);
}
