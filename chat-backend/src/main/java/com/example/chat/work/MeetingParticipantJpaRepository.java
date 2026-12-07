package com.example.chat.work;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

public interface MeetingParticipantJpaRepository extends JpaRepository<MeetingParticipantEntity, MeetingParticipantEntity.Key> {

    @Query("select mp from MeetingParticipantEntity mp where mp.id.meetingId = :meetingId")
    List<MeetingParticipantEntity> findByMeetingId(@Param("meetingId") String meetingId);

    @Query("select mp from MeetingParticipantEntity mp where mp.id.meetingId = :meetingId and mp.id.userId = :userId")
    Optional<MeetingParticipantEntity> findByMeetingIdAndUserId(@Param("meetingId") String meetingId, @Param("userId") String userId);
}
