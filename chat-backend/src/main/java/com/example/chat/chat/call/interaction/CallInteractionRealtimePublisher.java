package com.example.chat.chat.call.interaction;

import com.example.chat.chat.call.CallParticipantEntity;
import com.example.chat.chat.call.CallParticipantRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.common.outbox.OutboxService;
import org.springframework.stereotype.Component;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Feature 022 — phát sự kiện poll/Q&A tới TỪNG participant đang trong cuộc gọi
 * qua kênh {@code system:{userId}} (R2). Tái dùng đúng cơ chế {@code
 * publishCallStatus}: khách được mời không sub kênh hội thoại vẫn nhận vì luôn
 * sub kênh system của chính mình (SC-004). Đi qua Outbox để bền + at-least-once;
 * client khử trùng theo {@code payload.id}.
 */
@Component
public class CallInteractionRealtimePublisher {

    /** Version schema envelope — cho phép tiến hoá không phá client cũ. */
    private static final int ENVELOPE_VERSION = 1;

    private final CallParticipantRepository participantRepo;
    private final OutboxService outboxService;

    public CallInteractionRealtimePublisher(CallParticipantRepository participantRepo,
                                            OutboxService outboxService) {
        this.participantRepo = participantRepo;
        this.outboxService = outboxService;
    }

    /** Gửi tới mọi participant đã tham gia (JOINED) của cuộc gọi. */
    public void broadcast(String callId, String type, Object payload) {
        Map<String, Object> envelope = new LinkedHashMap<>();
        envelope.put("v", ENVELOPE_VERSION);
        envelope.put("type", type);
        envelope.put("callId", callId);
        envelope.put("ts", Instant.now().toEpochMilli());
        envelope.put("payload", payload);

        for (CallParticipantEntity participant : participantRepo.findByKeyCallId(callId)) {
            if (CallParticipantEntity.STATE_JOINED.equals(participant.getState())) {
                outboxService.saveEvent(ChannelNames.system(participant.getUserId()), envelope);
            }
        }
    }
}
