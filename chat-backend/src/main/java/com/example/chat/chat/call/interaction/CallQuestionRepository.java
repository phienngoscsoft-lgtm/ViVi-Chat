package com.example.chat.chat.call.interaction;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface CallQuestionRepository extends JpaRepository<CallQuestionEntity, String> {

    /** Câu hỏi của một cuộc gọi, ưu tiên nhiều upvote rồi cũ → mới (FR-013b). */
    List<CallQuestionEntity> findByCallIdOrderByUpvoteCountDescCreatedAtAsc(String callId);

    /**
     * Đọc câu hỏi và KHOÁ dòng tới hết transaction ({@code SELECT … FOR UPDATE}).
     *
     * <p>{@code upvote_count} được cộng trong Java rồi ghi lại cả dòng: không khoá
     * thì hai người upvote cùng lúc chỉ được tính một, một người bấm đúp thì lượt
     * sau đụng khoá chính và nhận 500, còn host đánh dấu "đã trả lời" đúng lúc có
     * người upvote có thể bị ghi đè mất (rà soát DB 2026-09-26).
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select q from CallQuestionEntity q where q.id = :id")
    Optional<CallQuestionEntity> findByIdForUpdate(@Param("id") String id);
}
