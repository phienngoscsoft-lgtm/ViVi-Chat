package com.example.chat.chat.call.interaction;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface CallQuestionUpvoteRepository
        extends JpaRepository<CallQuestionUpvoteEntity, CallQuestionUpvoteEntity.Key> {

    boolean existsByQuestionIdAndUserId(String questionId, String userId);

    /** Các câu hỏi mà user đã upvote trong tập cho trước — dựng cờ upvotedByMe. */
    List<CallQuestionUpvoteEntity> findByUserIdAndQuestionIdIn(String userId, List<String> questionIds);
}
