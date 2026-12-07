package com.example.chat.work;

import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;
import java.util.Optional;

@Repository
public class MeetingRepository {

    private final MeetingJpaRepository jpa;
    private final MeetingParticipantJpaRepository participantJpa;

    public MeetingRepository(MeetingJpaRepository jpa, MeetingParticipantJpaRepository participantJpa) {
        this.jpa = jpa;
        this.participantJpa = participantJpa;
    }

    @Transactional
    public Meeting save(MeetingEntity entity) {
        return jpa.save(entity).toDomain();
    }

    public List<Meeting> findMyMeetings(String userId) {
        return jpa.findMyMeetings(userId).stream().map(MeetingEntity::toDomain).toList();
    }

    public Optional<MeetingEntity> findEntityById(String id) {
        return jpa.findById(id);
    }

    public Optional<Meeting> findById(String id) {
        return jpa.findById(id).map(MeetingEntity::toDomain);
    }

    @Transactional
    public MeetingParticipant saveParticipant(MeetingParticipantEntity entity) {
        return participantJpa.save(entity).toDomain();
    }

    public List<MeetingParticipant> findParticipantsByMeetingId(String meetingId) {
        return participantJpa.findByMeetingId(meetingId).stream()
                .map(MeetingParticipantEntity::toDomain)
                .toList();
    }

    public Optional<MeetingParticipant> findParticipant(String meetingId, String userId) {
        return participantJpa.findByMeetingIdAndUserId(meetingId, userId)
                .map(MeetingParticipantEntity::toDomain);
    }

    @Transactional
    public void updateParticipantStatus(String meetingId, String userId, String status) {
        var opt = participantJpa.findByMeetingIdAndUserId(meetingId, userId);
        if (opt.isPresent()) {
            var participant = opt.get();
            participant.setStatus(status);
            participantJpa.save(participant);
        } else {
            // Chỉ còn gặp khi người tạo chưa có hàng participant. Quyền phản hồi do
            // MeetingService kiểm trước — repository không tự quyết ai được tham gia.
            var participant = new MeetingParticipantEntity(meetingId, userId, status);
            participantJpa.save(participant);
        }
    }
}
