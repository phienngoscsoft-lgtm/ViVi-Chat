package com.example.chat.work;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface MeetingJpaRepository extends JpaRepository<MeetingEntity, String> {

    @Query("""
        select m from MeetingEntity m
        where m.creatorId = :userId or exists (
            select mp from MeetingParticipantEntity mp 
            where mp.id.meetingId = m.id and mp.id.userId = :userId
        )
        order by m.startTime asc
    """)
    List<MeetingEntity> findMyMeetings(@Param("userId") String userId);
}
