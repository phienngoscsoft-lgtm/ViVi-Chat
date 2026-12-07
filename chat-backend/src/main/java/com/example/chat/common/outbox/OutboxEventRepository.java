package com.example.chat.common.outbox;

import org.springframework.data.domain.Pageable;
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
public interface OutboxEventRepository extends JpaRepository<OutboxEventEntity, String> {

    /**
     * Event cần (thử lại) xử lý: PENDING/FAILED, hoặc PROCESSING đã "treo" quá lâu
     * (worker chết giữa lúc gọi mạng) — {@code lastAttempt} cũ hơn {@code staleBefore}.
     */
    @Query("SELECT e FROM OutboxEventEntity e "
            + "WHERE e.status = 'PENDING' OR e.status = 'FAILED' "
            + "   OR (e.status = 'PROCESSING' AND (e.lastAttempt IS NULL OR e.lastAttempt < :staleBefore)) "
            + "ORDER BY e.createdAt ASC")
    List<OutboxEventEntity> findProcessableEvents(@Param("staleBefore") Instant staleBefore, Pageable pageable);

    @Query(value = "SELECT * FROM outbox_events WHERE id = :id FOR UPDATE SKIP LOCKED", nativeQuery = true)
    Optional<OutboxEventEntity> findByIdForUpdateSkipLocked(@Param("id") String id);

    /**
     * GC (DB-03): xoá cứng các event đã publish xong ({@code PROCESSED}) cũ hơn {@code before}.
     * Chỉ xoá PROCESSED — event DEAD_LETTER được giữ lại làm bằng chứng lỗi để điều tra.
     * Dùng index {@code idx_outbox_events_status_created_at (status, created_at)}.
     */
    @Modifying
    @Transactional
    @Query("DELETE FROM OutboxEventEntity e WHERE e.status = 'PROCESSED' AND e.createdAt < :before")
    int deleteProcessedOlderThan(@Param("before") Instant before);

    /**
     * Thay payload của event đã publish xong ({@code PROCESSED}) trước {@code before} bằng
     * {@code scrubbedPayload} — dòng vẫn ở lại tới lượt GC xoá. Cùng index với GC.
     */
    @Modifying
    @Transactional
    @Query("""
            UPDATE OutboxEventEntity e SET e.payload = :scrubbedPayload
            WHERE e.status = 'PROCESSED' AND e.createdAt < :before AND e.payload <> :scrubbedPayload
            """)
    int scrubPayloadsProcessedBefore(@Param("before") Instant before,
                                     @Param("scrubbedPayload") String scrubbedPayload);

    /**
     * Đếm số event đang ở {@code DEAD_LETTER} để cảnh báo vận hành (DB-03).
     */
    @Query("SELECT COUNT(e) FROM OutboxEventEntity e WHERE e.status = 'DEAD_LETTER'")
    long countDeadLetter();

    /**
     * Đếm event theo trạng thái — dùng cho metric vận hành (OBS-01).
     * {@code PENDING} tồn đọng nhiều nghĩa là đường dispatch tức thì không theo kịp
     * và realtime đang phải chờ scheduler; đó là tín hiệu sớm cho PERF-01.
     */
    long countByStatus(String status);
}
