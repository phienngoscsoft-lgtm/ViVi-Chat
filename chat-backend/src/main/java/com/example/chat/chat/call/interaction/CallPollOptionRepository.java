package com.example.chat.chat.call.interaction;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface CallPollOptionRepository extends JpaRepository<CallPollOptionEntity, String> {

    /** Phương án của một poll, đúng thứ tự hiển thị. */
    List<CallPollOptionEntity> findByPollIdOrderByPositionAsc(String pollId);
}
