package com.example.chat.work;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

@Service
public class MeetingService {

    private final MeetingRepository meetingRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;

    public MeetingService(MeetingRepository meetingRepo,
                          ConversationMemberRepository memberRepo,
                          UserRepository userRepo) {
        this.meetingRepo = meetingRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
    }

    @Transactional
    public WorkDtos.MeetingResponse createMeeting(String creatorId, WorkDtos.CreateMeetingRequest req) {
        if (req.endTime().isBefore(req.startTime())) {
            throw ApiException.badRequest("INVALID_TIME", "Thời gian kết thúc phải sau thời gian bắt đầu");
        }
        // Trước đây cả hai đều không được kiểm: gắn được cuộc họp vào hội thoại mình
        // không ở trong, và id người không tồn tại thì vỡ khoá ngoại thành lỗi 500 (SEC-25).
        verifyMemberIfPresent(creatorId, req.conversationId());
        verifyUsersExist(req.participantUserIds());

        String meetingId = "meet_" + UlidCreator.nextUlid();
        var meetingEntity = new MeetingEntity(
                meetingId,
                req.title(),
                req.description(),
                req.startTime(),
                req.endTime(),
                req.location(),
                req.conversationId(),
                creatorId,
                Instant.now()
        );

        var savedMeeting = meetingRepo.save(meetingEntity);

        // Auto add creator as accepted participant
        meetingRepo.saveParticipant(new MeetingParticipantEntity(meetingId, creatorId, "accepted"));

        // Add other participants as pending
        if (req.participantUserIds() != null) {
            for (String userId : req.participantUserIds()) {
                if (!userId.equals(creatorId)) {
                    meetingRepo.saveParticipant(new MeetingParticipantEntity(meetingId, userId, "pending"));
                }
            }
        }

        var participants = meetingRepo.findParticipantsByMeetingId(meetingId);
        return WorkDtos.MeetingResponse.from(savedMeeting, participants);
    }

    public List<WorkDtos.MeetingResponse> findMyMeetings(String userId) {
        var meetings = meetingRepo.findMyMeetings(userId);
        List<WorkDtos.MeetingResponse> responses = new ArrayList<>();
        for (var meeting : meetings) {
            var participants = meetingRepo.findParticipantsByMeetingId(meeting.id());
            responses.add(WorkDtos.MeetingResponse.from(meeting, participants));
        }
        return responses;
    }

    /**
     * Phản hồi lời mời họp. Chỉ người tạo hoặc người đã được mời mới phản hồi
     * được; người ngoài nhận đúng câu trả lời như cuộc họp không tồn tại, để id
     * đoán mò không xác nhận được gì và không lộ nội dung/danh sách người họp.
     */
    @Transactional
    public WorkDtos.MeetingResponse respondMeeting(String userId, String meetingId, String status) {
        var meeting = meetingRepo.findById(meetingId)
                .filter(found -> isInvited(found, userId))
                .orElseThrow(() -> ApiException.notFound("Cuộc họp không tồn tại"));

        if (!"accepted".equals(status) && !"declined".equals(status) && !"pending".equals(status)) {
            throw ApiException.badRequest("INVALID_STATUS", "Trạng thái phản hồi không hợp lệ");
        }

        meetingRepo.updateParticipantStatus(meetingId, userId, status);
        var participants = meetingRepo.findParticipantsByMeetingId(meetingId);
        return WorkDtos.MeetingResponse.from(meeting, participants);
    }

    private void verifyUsersExist(List<String> userIds) {
        if (userIds == null || userIds.isEmpty()) {
            return;
        }
        var uniqueIds = new java.util.HashSet<>(userIds);
        if (userRepo.findAllById(uniqueIds).size() != uniqueIds.size()) {
            throw ApiException.badRequest("INVALID_PARTICIPANT", "Có người được mời không tồn tại");
        }
    }

    private boolean isInvited(Meeting meeting, String userId) {
        return userId.equals(meeting.creatorId())
                || meetingRepo.findParticipant(meeting.id(), userId).isPresent();
    }

    /** Gắn vào một hội thoại thì người tạo phải là thành viên của hội thoại đó. */
    private void verifyMemberIfPresent(String userId, String conversationId) {
        if (conversationId == null || conversationId.isBlank()) {
            return;
        }
        if (!memberRepo.existsById(new ConversationMemberEntity.Key(conversationId, userId))) {
            throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không phải thành viên của cuộc trò chuyện này");
        }
    }
}
