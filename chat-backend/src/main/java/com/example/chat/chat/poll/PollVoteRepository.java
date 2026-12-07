package com.example.chat.chat.poll;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;
import java.util.List;

@Repository
public interface PollVoteRepository extends JpaRepository<PollVoteEntity, PollVoteEntity.Key> {

    /**
     * Toàn bộ phiếu của 1 poll — dùng dựng kết quả (đếm + danh sách voter).
     *
     * Thứ tự (createdAt, userId) là **hợp đồng client dựa vào**, không phải chi
     * tiết cài đặt: màn "Chi tiết bình chọn" liệt kê người bỏ phiếu theo đúng
     * thứ tự này, nên bỏ ORDER BY sẽ khiến danh sách nhảy chỗ ngẫu nhiên giữa
     * hai lần mở. userId là khoá phụ vì nhiều phiếu của cùng một người được ghi
     * cùng thời điểm khi họ chọn nhiều phương án trong một request.
     * Xem specs/026-room-poll/contracts/poll-voter-order.md.
     */
    List<PollVoteEntity> findByPollIdOrderByCreatedAtAscUserIdAsc(String pollId);

    /** Phiếu của 1 user trong 1 poll — dùng khi thay phiếu. */
    List<PollVoteEntity> findByPollIdAndUserId(String pollId, String userId);

    @Transactional
    void deleteByPollIdAndUserId(String pollId, String userId);
}
