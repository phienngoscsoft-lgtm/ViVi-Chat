package com.example.chat.chat.poll;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public interface PollOptionRepository extends JpaRepository<PollOptionEntity, String> {

    /** Phương án của 1 poll, đúng thứ tự hiển thị. */
    List<PollOptionEntity> findByPollIdOrderByPositionAsc(String pollId);
}
