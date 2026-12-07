package com.example.chat.chat.call;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Instant;

/**
 * Feature 017 — Hai lưới an toàn chạy nền, backend không bao giờ để cuộc gọi treo:
 * <ul>
 *   <li>Đổ chuông quá {@code app.call.ring-timeout-seconds} → ENDED(missed) (FR-005).</li>
 *   <li>Participant rớt kết nối quá {@code reconnect-grace-seconds} không quay lại
 *       → coi như rời hẳn; người cuối rời thì cuộc gọi kết thúc (FR-012).</li>
 * </ul>
 * Quét mỗi 5 giây — truy vấn indexed, rẻ; độ trễ tối đa 5s chấp nhận được so với
 * timeout 60s/30s.
 */
@Component
public class CallRingTimeoutJob {

    private static final Logger log = LoggerFactory.getLogger(CallRingTimeoutJob.class);
    private static final long SCAN_INTERVAL_MS = 5_000;

    private final CallRepository callRepo;
    private final CallParticipantRepository participantRepo;
    private final CallLifecycleService callService;
    private final CallProperties callProps;

    public CallRingTimeoutJob(CallRepository callRepo,
                              CallParticipantRepository participantRepo,
                              CallLifecycleService callService,
                              CallProperties callProps) {
        this.callRepo = callRepo;
        this.participantRepo = participantRepo;
        this.callService = callService;
        this.callProps = callProps;
    }

    @Scheduled(fixedDelay = SCAN_INTERVAL_MS)
    public void sweep() {
        expireRingingCalls();
        expireDisconnectedParticipants();
    }

    private void expireRingingCalls() {
        var deadline = Instant.now().minusSeconds(callProps.ringTimeoutSeconds());
        for (var call : callRepo.findRingingStartedBefore(deadline)) {
            log.info("Cuộc gọi {} đổ chuông quá {}s — chuyển missed",
                    call.getId(), callProps.ringTimeoutSeconds());
            callService.onRingTimeout(call);
        }
    }

    private void expireDisconnectedParticipants() {
        var deadline = Instant.now().minusSeconds(callProps.reconnectGraceSeconds());
        for (var participant : participantRepo.findDisconnectedBefore(deadline)) {
            log.info("Participant {} của cuộc gọi {} rớt quá {}s — coi như rời",
                    participant.getUserId(), participant.getCallId(),
                    callProps.reconnectGraceSeconds());
            callService.onReconnectGraceExpired(participant);
        }
    }
}
