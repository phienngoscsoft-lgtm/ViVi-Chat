package com.example.chat.chat.call.interaction;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface CallPollVoteRepository extends JpaRepository<CallPollVoteEntity, CallPollVoteEntity.Key> {

    /** Toàn bộ phiếu của một poll — dựng kết quả tổng hợp. */
    List<CallPollVoteEntity> findByPollId(String pollId);

    /** Đã có phiếu của user cho poll này chưa — khoá sau submit (R3). */
    boolean existsByPollIdAndUserId(String pollId, String userId);

    /** Phiếu của một user trong một poll — suy myVote. */
    List<CallPollVoteEntity> findByPollIdAndUserId(String pollId, String userId);
}
