package com.example.chat.chat.call.interaction;

import com.example.chat.chat.call.CallEntity;
import com.example.chat.chat.call.CallParticipantEntity;
import com.example.chat.chat.call.CallParticipantRepository;
import com.example.chat.chat.call.CallRepository;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

/**
 * Feature 022 — kiểm quyền/điều kiện dùng chung cho poll & Q&A: cuộc gọi còn
 * sống, người gọi là participant, và vai trò host (= {@code initiator_id}, R5).
 * Gom ở một chỗ để hai service không lặp logic (Constitution IV).
 */
@Component
public class CallInteractionAccess {

    private final CallRepository callRepo;
    private final CallParticipantRepository participantRepo;

    public CallInteractionAccess(CallRepository callRepo,
                                 CallParticipantRepository participantRepo) {
        this.callRepo = callRepo;
        this.participantRepo = participantRepo;
    }

    /** Cuộc gọi phải tồn tại và chưa kết thúc — poll/Q&A chỉ có nghĩa khi đang gọi. */
    public CallEntity requireLiveCall(String callId) {
        CallEntity call = callRepo.findById(callId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy cuộc gọi"));
        if (CallEntity.STATUS_ENDED.equals(call.getStatus())) {
            throw ApiException.conflict("CALL_ENDED", "Cuộc gọi đã kết thúc");
        }
        return call;
    }

    /** Người gọi phải đã tham gia (JOINED) cuộc gọi. */
    public void requireParticipant(String callId, String userId) {
        var participant = participantRepo
                .findById(new CallParticipantEntity.Key(callId, userId))
                .orElse(null);
        if (participant == null
                || !CallParticipantEntity.STATE_JOINED.equals(participant.getState())) {
            throw ApiException.forbidden("NOT_IN_CALL",
                    "Bạn không ở trong cuộc gọi này");
        }
    }

    /** Chỉ host (người khởi tạo cuộc gọi) được phép. */
    public void requireHost(CallEntity call, String userId) {
        if (!call.getInitiatorId().equals(userId)) {
            throw ApiException.forbidden("NOT_HOST",
                    "Chỉ người chủ trì cuộc gọi được phép thực hiện thao tác này");
        }
    }
}
