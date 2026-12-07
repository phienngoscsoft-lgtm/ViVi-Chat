package com.example.chat.common.task;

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
public interface BackgroundTaskRepository extends JpaRepository<BackgroundTaskEntity, String> {

    @Query("SELECT t FROM BackgroundTaskEntity t WHERE t.status = 'PENDING' OR t.status = 'FAILED' ORDER BY t.createdAt ASC")
    List<BackgroundTaskEntity> findPendingTasks(Pageable pageable);

    @Query(value = "SELECT * FROM background_tasks WHERE id = :id FOR UPDATE SKIP LOCKED", nativeQuery = true)
    Optional<BackgroundTaskEntity> findByIdForUpdateSkipLocked(@Param("id") String id);

    /**
     * GC (DB-03): xoá cứng các task đã xử lý xong ({@code PROCESSED}) cũ hơn {@code before}.
     * Chỉ xoá PROCESSED — task DEAD_LETTER được giữ lại làm bằng chứng lỗi để điều tra.
     * Dùng index {@code idx_background_tasks_status_created_at (status, created_at)}.
     */
    @Modifying
    @Transactional
    @Query("DELETE FROM BackgroundTaskEntity t WHERE t.status = 'PROCESSED' AND t.createdAt < :before")
    int deleteProcessedOlderThan(@Param("before") Instant before);

    /**
     * Đếm số task đang ở {@code DEAD_LETTER} để cảnh báo vận hành (DB-03).
     */
    @Query("SELECT COUNT(t) FROM BackgroundTaskEntity t WHERE t.status = 'DEAD_LETTER'")
    long countDeadLetter();
}
