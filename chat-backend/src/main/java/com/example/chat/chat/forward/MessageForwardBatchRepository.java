package com.example.chat.chat.forward;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.Optional;

public interface MessageForwardBatchRepository
        extends JpaRepository<MessageForwardBatchEntity, String> {

    /** Idempotency lookup. */
    Optional<MessageForwardBatchEntity> findByCallerUserIdAndClientBatchId(
            String callerUserId, String clientBatchId);

    /** Xoá snapshot idempotency đã quá thời gian còn có thể bị gửi lại — {@link ForwardBatchGcJob}. */
    @Modifying
    @Transactional
    @Query("DELETE FROM MessageForwardBatchEntity b WHERE b.createdAt < :before")
    int deleteCreatedBefore(@Param("before") Instant before);
}
