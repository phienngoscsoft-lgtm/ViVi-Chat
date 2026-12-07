package com.example.chat.chat.call;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.call.interaction.CallPollService;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.livekit.LivekitProperties;
import com.example.chat.livekit.LivekitRoomClient;
import com.example.chat.livekit.LivekitTokenService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Feature 017 — Nguồn sự thật DUY NHẤT cho vòng đời cuộc gọi (research R4):
 * {@code RINGING → ACTIVE → ENDED(outcome)}. Mọi chuyển trạng thái đi qua đây;
 * client không tự quyết outcome. LiveKit chỉ là media plane — webhook của nó
 * (joined/left/finished) là tín hiệu đầu vào, không phải trạng thái.
 *
 * <p>Lưu ý transaction: cố ý KHÔNG bọc cả luồng trong một transaction — cuộc
 * gọi kết thúc vì "callee bận" vẫn phải để lại bản ghi + tin nhắn nhỡ (FR-008)
 * ngay cả khi request trả 409. Bất biến quan trọng nhất (một cuộc gọi sống /
 * hội thoại) do partial unique index của DB bảo vệ.
 */
@Service
public class CallLifecycleService {

    private static final Logger log = LoggerFactory.getLogger(CallLifecycleService.class);

    private final CallRepository callRepo;
    private final CallParticipantRepository participantRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final DmProvisioningService dmProvisioning;
    private final UserRepository userRepo;
    private final MessageRepository messageRepo;
    private final MessageService messageService;
    private final OutboxService outboxService;
    private final LivekitTokenService tokenService;
    private final LivekitProperties livekitProps;
    private final LivekitRoomClient roomClient;
    private final CallProperties callProps;
    private final AvatarProperties avatarProps;
    private final CallPollService callPollService;
    /**
     * Transaction riêng cho bước ghi một cuộc gọi mới. {@code REQUIRES_NEW} để khi
     * đụng {@code uq_calls_live_per_conversation} thì chỉ transaction con chết — bước
     * đọc lại cuộc gọi của bên thắng vẫn chạy được (cùng lý do MyDocumentsStoreCreator).
     */
    private final TransactionTemplate newCallTransaction;

    public CallLifecycleService(CallRepository callRepo,
                                CallParticipantRepository participantRepo,
                                ConversationRepository conversationRepo,
                                ConversationMemberRepository memberRepo,
                                DmProvisioningService dmProvisioning,
                                UserRepository userRepo,
                                MessageRepository messageRepo,
                                MessageService messageService,
                                OutboxService outboxService,
                                LivekitTokenService tokenService,
                                LivekitProperties livekitProps,
                                LivekitRoomClient roomClient,
                                CallProperties callProps,
                                AvatarProperties avatarProps,
                                CallPollService callPollService,
                                PlatformTransactionManager transactionManager) {
        this.callRepo = callRepo;
        this.participantRepo = participantRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.dmProvisioning = dmProvisioning;
        this.userRepo = userRepo;
        this.messageRepo = messageRepo;
        this.messageService = messageService;
        this.outboxService = outboxService;
        this.tokenService = tokenService;
        this.livekitProps = livekitProps;
        this.roomClient = roomClient;
        this.callProps = callProps;
        this.avatarProps = avatarProps;
        this.callPollService = callPollService;
        this.newCallTransaction = new TransactionTemplate(transactionManager);
        this.newCallTransaction.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    /**
     * FR-018 — Thành viên bị xoá khỏi phòng khi đang trong cuộc gọi của phòng:
     * đá khỏi LiveKit room + chốt trạng thái rời. Gọi từ RoomMembershipService.
     * No-op nếu phòng không có cuộc gọi sống hoặc user không trong cuộc gọi.
     */
    public void removeFromActiveCall(String userId, String conversationId) {
        callRepo.findLiveByConversationId(conversationId).ifPresent(call -> {
            var participant = participantRepo
                    .findById(new CallParticipantEntity.Key(call.getId(), userId))
                    .orElse(null);
            if (participant == null
                    || !CallParticipantEntity.STATE_JOINED.equals(participant.getState())) {
                return;
            }
            roomClient.removeParticipant(call.livekitRoomName(), userId);
            markLeft(call, userId);
        });
    }

    // ===== Bắt đầu / tham gia =====

    /**
     * Bắt đầu cuộc gọi (FR-001). Hội thoại đã có cuộc gọi sống → join cuộc đó
     * thay vì tạo mới (edge case hai người bấm gọi gần đồng thời).
     */
    public CallDtos.JoinInfo createCall(String callerId, CallDtos.CreateCallRequest req) {
        ConversationEntity conversation =
                resolveConversation(callerId, req.conversationId(), req.peerId());
        verifyMembership(callerId, conversation.getId());

        var existing = callRepo.findLiveByConversationId(conversation.getId());
        if (existing.isPresent()) {
            return join(callerId, existing.get());
        }

        if (participantRepo.isUserBusy(callerId)) {
            throw new ApiException(HttpStatus.CONFLICT, "CALLER_BUSY",
                    "Bạn đang trong một cuộc gọi khác");
        }

        List<String> otherMemberIds = memberRepo.findByConversationId(conversation.getId())
                .stream()
                .map(ConversationMemberEntity::getUserId)
                .filter(id -> !id.equals(callerId))
                .toList();

        // 1-1: người kia bận → ghi cuộc gọi ENDED(busy) + tin nhắn nhỡ rồi báo
        // 409 cho người gọi (FR-008). Nhóm: người bận chỉ bị đánh dấu missed.
        boolean isDm = !conversation.isRoom();
        if (isDm && otherMemberIds.size() == 1
                && participantRepo.isUserBusy(otherMemberIds.get(0))) {
            // Người kia "bận" có thể chính vì họ vừa gọi mình trong hội thoại này
            // (hai bên cùng bấm gọi) — khi đó nối vào, không phải "máy bận".
            var justStarted = callRepo.findLiveByConversationId(conversation.getId());
            if (justStarted.isPresent()) {
                return join(callerId, justStarted.get());
            }
            recordBusyCall(callerId, conversation, req.mediaType(), otherMemberIds.get(0));
            throw new ApiException(HttpStatus.CONFLICT, "CALLEE_BUSY", "Máy bận");
        }

        User initiator = userRepo.findById(callerId).orElseThrow();
        CallEntity call;
        try {
            call = newCallTransaction.execute(status ->
                    startCall(conversation, initiator, req.mediaType(), otherMemberIds));
        } catch (DataIntegrityViolationException raceLost) {
            // Bên kia vừa mở cuộc gọi trong hội thoại này (hai bên cùng bấm gọi) —
            // nối vào cuộc đó như spec yêu cầu thay vì báo lỗi (rà soát DB 2026-09-26, P7).
            var winner = callRepo.findLiveByConversationId(conversation.getId())
                    .orElseThrow(() -> raceLost);
            return join(callerId, winner);
        }
        publishCallStatus(call, conversation);

        return joinInfo(call, initiator);
    }

    /**
     * Ghi cuộc gọi mới cùng participants và lời mời — gọi trong MỘT transaction để
     * bên kia (nếu thua cuộc đua mở cuộc gọi) nối vào thấy đủ cả cuộc gọi lẫn dòng
     * participant của chính họ, không thấy cuộc gọi dở dang.
     */
    private CallEntity startCall(ConversationEntity conversation, User initiator,
                                 String mediaType, List<String> otherMemberIds) {
        Instant now = Instant.now();
        var call = new CallEntity("call_" + UlidCreator.nextUlid(),
                conversation.getId(), initiator.id(), mediaType, now);
        // saveAndFlush để va chạm uq_calls_live_per_conversation nổ NGAY tại đây.
        callRepo.saveAndFlush(call);
        participantRepo.save(new CallParticipantEntity(
                call.getId(), initiator.id(), CallParticipantEntity.STATE_JOINED));

        for (String memberId : otherMemberIds) {
            if (participantRepo.isUserBusy(memberId)) {
                participantRepo.save(new CallParticipantEntity(
                        call.getId(), memberId, CallParticipantEntity.STATE_MISSED));
                continue;
            }
            participantRepo.save(new CallParticipantEntity(
                    call.getId(), memberId, CallParticipantEntity.STATE_INVITED));
            outboxService.saveEvent(ChannelNames.system(memberId),
                    inviteEvent(call, conversation, initiator, now));
        }
        return call;
    }

    /** Chấp nhận lời mời / tham gia cuộc gọi đang diễn ra (FR-003, FR-014). */
    public CallDtos.JoinInfo accept(String userId, String callId) {
        var call = loadLiveCall(callId);
        return join(userId, call);
    }

    /**
     * Package-private (thay vì private) để test tái hiện được lượt nhấc máy cầm bản đọc
     * cuộc gọi đã cũ — người gọi huỷ xen giữa lúc đọc và lúc ghi.
     */
    CallDtos.JoinInfo join(String userId, CallEntity call) {
        var conversation = conversationRepo.findById(call.getConversationId()).orElseThrow();
        verifyCanJoin(userId, call);

        var participant = participantRepo
                .findById(new CallParticipantEntity.Key(call.getId(), userId))
                .orElseGet(() -> new CallParticipantEntity(
                        call.getId(), userId, CallParticipantEntity.STATE_INVITED));
        boolean alreadyJoined = CallParticipantEntity.STATE_JOINED.equals(participant.getState());

        if (!alreadyJoined) {
            if (participantRepo.isUserBusy(userId)) {
                throw new ApiException(HttpStatus.CONFLICT, "CALLER_BUSY",
                        "Bạn đang trong một cuộc gọi khác");
            }
            long joinedCount = participantRepo.countByKeyCallIdAndState(
                    call.getId(), CallParticipantEntity.STATE_JOINED);
            if (joinedCount >= callProps.maxParticipants()) {
                throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "CALL_FULL",
                        "Cuộc gọi đã đủ " + callProps.maxParticipants() + " người");
            }
        }

        // Accept đầu tiên chuyển RINGING → ACTIVE (answeredAt = mốc tính thời
        // lượng). Webhook participant_joined sau đó chỉ xác nhận media đã nối.
        // Chốt TRƯỚC khi ghi participant: nhấc máy đúng lúc người gọi huỷ thì lượt này
        // thua và nhận 410 ở đây, chưa kịp ghi JOINED vào cuộc gọi đã kết thúc — dòng
        // đó khiến người được gọi không thấy cuộc gọi nhỡ (rà soát DB 2026-09-26).
        if (CallEntity.STATUS_RINGING.equals(call.getStatus())
                && !userId.equals(call.getInitiatorId())) {
            markAnswered(call);
        }

        if (!alreadyJoined) {
            participant.setState(CallParticipantEntity.STATE_JOINED);
            participant.setDisconnectedAt(null);
            participantRepo.save(participant);
        }

        // Dừng chuông trên các thiết bị còn lại của chính user này (FR-021).
        publishRingStop(userId, call.getId(), "accepted_elsewhere");
        publishCallStatus(call, conversation);

        return joinInfo(call, userRepo.findById(userId).orElseThrow());
    }

    /**
     * Chuyển RINGING → ACTIVE bằng UPDATE có điều kiện, không lưu cả dòng: người được
     * gọi bấm nghe đúng lúc người gọi huỷ thì {@code call} đọc ở đầu request đã cũ.
     * Thua cuộc đua mà cuộc gọi vẫn sống (người khác nhấc trước) thì đi tiếp bình
     * thường; cuộc gọi vừa kết thúc thì trả 410 như mọi lượt nhấc máy muộn.
     */
    private void markAnswered(CallEntity call) {
        Instant answeredAt = Instant.now();
        if (callRepo.markAnswered(call.getId(), answeredAt) == 1) {
            call.setStatus(CallEntity.STATUS_ACTIVE);
            call.setAnsweredAt(answeredAt);
            return;
        }
        var current = loadLiveCall(call.getId());
        call.setStatus(current.getStatus());
        call.setAnsweredAt(current.getAnsweredAt());
    }

    /**
     * Mời thêm người vào cuộc gọi đang diễn ra (mô hình Zalo). Người mời phải
     * đang trong cuộc gọi. Khách được mời chỉ tham gia phiên gọi — KHÔNG trở
     * thành thành viên hội thoại (quyền vào cuộc gọi tách khỏi membership qua
     * {@link #verifyCanJoin}). Mỗi khách nhận {@code call.invite} (kèm push) và
     * đổ chuông như cuộc gọi đến.
     */
    public void inviteParticipants(String inviterId, String callId, List<String> userIds) {
        // Một lượt không mời quá số người một cuộc gọi chứa được: danh sách dài hơn chỉ
        // có tác dụng làm đổ chuông hàng loạt (SEC-18).
        if (userIds.size() > callProps.maxParticipants()) {
            throw ApiException.badRequest("TOO_MANY_INVITEES",
                    "Mỗi lần chỉ mời tối đa " + callProps.maxParticipants() + " người");
        }
        var call = loadLiveCall(callId);
        requireInCall(inviterId, call);
        if (countByState(callId, CallParticipantEntity.STATE_JOINED) >= callProps.maxParticipants()) {
            throw new ApiException(HttpStatus.UNPROCESSABLE_ENTITY, "CALL_FULL",
                    "Cuộc gọi đã đủ " + callProps.maxParticipants() + " người");
        }

        var conversation = conversationRepo.findById(call.getConversationId()).orElseThrow();
        User inviter = userRepo.findById(inviterId).orElseThrow();
        Instant now = Instant.now();

        for (String inviteeId : userIds.stream().distinct().toList()) {
            // Tài khoản đã khoá không nghe máy được — mời chỉ làm đổ chuông vô ích.
            if (inviteeId.equals(inviterId)
                    || userRepo.findById(inviteeId).filter(User::isActive).isEmpty()) {
                continue;
            }
            var existing = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, inviteeId))
                    .orElse(null);
            if (existing != null
                    && CallParticipantEntity.STATE_JOINED.equals(existing.getState())) {
                continue; // đã trong cuộc gọi — bỏ qua
            }
            // Đang bận cuộc gọi KHÁC → không mời + không đẩy push (giống createCall):
            // tránh push "call_invite" cho người không thể join (accept sẽ 409 BUSY).
            if (participantRepo.isUserBusy(inviteeId)) {
                continue;
            }
            // Mời lại người từng nhỡ/từ chối/rời: đưa về trạng thái invited.
            if (existing != null) {
                existing.setState(CallParticipantEntity.STATE_INVITED);
                existing.setDisconnectedAt(null);
                existing.setLeftAt(null);
                participantRepo.save(existing);
            } else {
                participantRepo.save(new CallParticipantEntity(
                        callId, inviteeId, CallParticipantEntity.STATE_INVITED));
            }
            outboxService.saveEvent(ChannelNames.system(inviteeId),
                    inviteEvent(call, conversation, inviter, now));
        }
        publishCallStatus(call, conversation);
    }

    // ===== Từ chối / hủy / rời =====

    /** Từ chối lời mời (FR-003). */
    public void decline(String userId, String callId) {
        var call = loadLiveCall(callId);
        verifyCanJoin(userId, call);

        var key = new CallParticipantEntity.Key(callId, userId);
        var participant = participantRepo.findById(key).orElse(null);
        // Đã tham gia rồi thì "từ chối" là vô nghĩa — bỏ qua thay vì hạ trạng
        // thái xuống declined. Client có thể gửi nhầm: UI cuộc gọi native của
        // Android phát sự kiện decline mỗi khi app dọn thông báo cuộc gọi, kể cả
        // ngay sau khi người dùng vừa bấm nghe. Hạ cấp người đang đàm thoại sẽ
        // làm số người tham gia tụt xuống 1 và cuộc gọi 1-1 bị chốt kết thúc.
        if (participant != null
                && CallParticipantEntity.STATE_JOINED.equals(participant.getState())) {
            return;
        }
        if (participant != null) {
            participant.setState(CallParticipantEntity.STATE_DECLINED);
            participantRepo.save(participant);
        }
        publishRingStop(userId, callId, "declined_elsewhere");

        // Không còn ai được mời đang đổ chuông → kết thúc với outcome declined.
        if (CallEntity.STATUS_RINGING.equals(call.getStatus())
                && countByState(callId, CallParticipantEntity.STATE_INVITED) == 0) {
            endCall(call, CallEntity.OUTCOME_DECLINED);
        }
    }

    /** Người gọi hủy khi đang đổ chuông (FR-004). */
    public void cancel(String userId, String callId) {
        var call = loadLiveCall(callId);
        if (!userId.equals(call.getInitiatorId())) {
            throw ApiException.forbidden("NOT_INITIATOR",
                    "Chỉ người gọi được hủy cuộc gọi");
        }
        if (!CallEntity.STATUS_RINGING.equals(call.getStatus())) {
            throw new ApiException(HttpStatus.GONE, "CALL_ENDED",
                    "Cuộc gọi đã được trả lời — dùng leave thay vì cancel");
        }
        endCall(call, CallEntity.OUTCOME_CANCELLED);
    }

    /** Chủ động rời cuộc gọi (FR-006) — fallback khi webhook chậm/mất. */
    public void leave(String userId, String callId) {
        var call = callRepo.findById(callId).orElseThrow(() ->
                ApiException.notFound("Cuộc gọi không tồn tại"));
        if (!call.isLive()) {
            return; // idempotent — cuộc gọi đã kết thúc rồi thì rời là no-op
        }
        markLeft(call, userId);
    }

    // ===== Tín hiệu từ LiveKit webhook =====

    /** Webhook {@code participant_joined} — media đã nối thật. */
    public void onParticipantJoined(String callId, String userId) {
        participantRepo.findById(new CallParticipantEntity.Key(callId, userId))
                .ifPresent(p -> {
                    p.setJoinedAt(p.getJoinedAt() == null ? Instant.now() : p.getJoinedAt());
                    p.setDisconnectedAt(null);
                    participantRepo.save(p);
                });
    }

    /**
     * Webhook {@code participant_left}. Rời chủ động → left; rớt kết nối →
     * chỉ đặt {@code disconnectedAt}, chờ grace 30s cho reconnect (FR-012) —
     * {@link CallRingTimeoutJob} quét và chốt rời hẳn.
     */
    public void onParticipantLeft(String callId, String userId, boolean isDisconnection) {
        var call = callRepo.findById(callId).orElse(null);
        if (call == null || !call.isLive()) {
            return;
        }
        if (isDisconnection) {
            participantRepo.findById(new CallParticipantEntity.Key(callId, userId))
                    .ifPresent(p -> {
                        if (CallParticipantEntity.STATE_JOINED.equals(p.getState())) {
                            p.setDisconnectedAt(Instant.now());
                            participantRepo.save(p);
                        }
                    });
            return;
        }
        markLeft(call, userId);
    }

    /** Webhook {@code room_finished} — LiveKit đã đóng room (trống quá timeout). */
    public void onRoomFinished(String callId) {
        callRepo.findById(callId).filter(CallEntity::isLive).ifPresent(call ->
                endCall(call, call.getAnsweredAt() != null
                        ? CallEntity.OUTCOME_COMPLETED
                        : CallEntity.OUTCOME_CANCELLED));
    }

    /**
     * Participant rớt quá grace — coi như rời hẳn (gọi từ job quét). Nếu việc
     * này kết thúc cuộc gọi thì outcome là {@code disconnected} (FR-012),
     * khác với rời chủ động ({@code completed}).
     */
    public void onReconnectGraceExpired(CallParticipantEntity participant) {
        callRepo.findById(participant.getCallId())
                .filter(CallEntity::isLive)
                .ifPresent(call -> markLeft(call, participant.getUserId(),
                        CallEntity.OUTCOME_DISCONNECTED));
    }

    /** Timeout đổ chuông (FR-005) — gọi từ {@link CallRingTimeoutJob}. */
    public void onRingTimeout(CallEntity call) {
        endCall(call, CallEntity.OUTCOME_MISSED);
    }

    // ===== Nội bộ =====

    private void markLeft(CallEntity call, String userId) {
        markLeft(call, userId, null);
    }

    /**
     * @param endOutcomeOverride outcome dùng nếu việc rời này kết thúc cuộc gọi
     *                           (vd disconnected khi hết grace); null = mặc định
     *                           completed/cancelled theo answeredAt.
     */
    private void markLeft(CallEntity call, String userId, String endOutcomeOverride) {
        var key = new CallParticipantEntity.Key(call.getId(), userId);
        participantRepo.findById(key).ifPresent(p -> {
            if (CallParticipantEntity.STATE_JOINED.equals(p.getState())) {
                p.setState(CallParticipantEntity.STATE_LEFT);
                p.setLeftAt(Instant.now());
                participantRepo.save(p);
            }
        });

        long joinedLeft = countByState(call.getId(), CallParticipantEntity.STATE_JOINED);
        if (joinedLeft == 0
                || (CallEntity.STATUS_ACTIVE.equals(call.getStatus()) && joinedLeft <= 1
                    && !isGroupCall(call))) {
            // Người cuối rời (FR-015); với 1-1 thì một bên rời là hết cuộc gọi.
            String defaultOutcome = call.getAnsweredAt() != null
                    ? CallEntity.OUTCOME_COMPLETED
                    : CallEntity.OUTCOME_CANCELLED;
            endCall(call, endOutcomeOverride != null && call.getAnsweredAt() != null
                    ? endOutcomeOverride
                    : defaultOutcome);
        } else {
            var conversation = conversationRepo.findById(call.getConversationId()).orElseThrow();
            publishCallStatus(call, conversation);
        }
    }

    /**
     * Chốt cuộc gọi — idempotent kể cả khi REST leave/cancel và webhook LiveKit
     * đua nhau (bắn cách nhau vài ms): {@link CallRepository#markEnded} là
     * atomic claim, chỉ luồng UPDATE được dòng mới chèn tin nhắn (FR-007).
     */
    public void endCall(CallEntity call, String outcome) {
        Instant now = Instant.now();
        if (callRepo.markEnded(call.getId(), outcome, now) == 0) {
            return; // luồng khác đã chốt cuộc gọi này rồi
        }
        // Ai chốt kết thúc và vì sao — mốc log quan trọng nhất khi truy "cuộc gọi
        // tự tắt": stack cho biết nhánh nào (leave REST, webhook LiveKit, job
        // timeout/grace) đã kích hoạt.
        log.info("[CALL-END] call={} outcome={} nguồn={}", call.getId(), outcome, callerFrame());
        var fresh = callRepo.findById(call.getId()).orElseThrow();

        // Feature 022 — tự đóng mọi bình chọn còn mở khi cuộc gọi kết thúc (R4).
        // Chạy một lần nhờ guard markEnded ở trên.
        callPollService.closeAllOpenPolls(fresh.getId());

        // Người được mời chưa phản hồi → missed (hiện "Cuộc gọi nhỡ" khi mở app).
        for (var p : participantRepo.findByKeyCallId(fresh.getId())) {
            if (CallParticipantEntity.STATE_INVITED.equals(p.getState())) {
                p.setState(CallParticipantEntity.STATE_MISSED);
                participantRepo.save(p);
                publishRingStop(p.getUserId(), fresh.getId(), ringStopReason(outcome));
            }
        }

        var conversation = conversationRepo.findById(fresh.getConversationId()).orElseThrow();
        if (fresh.getMessageId() == null) {
            fresh.setMessageId(insertCallMessage(fresh, conversation, now));
        }
        callRepo.save(fresh);
        publishCallStatus(fresh, conversation);

        // Đóng phòng media: ai không nhận được call.status ở trên (mất kết nối
        // realtime) vẫn bị LiveKit ngắt và rời được màn hình gọi.
        roomClient.deleteRoom(fresh.livekitRoomName());
    }

    /**
     * Chuỗi mô tả nhánh gọi tới {@link #endCall} (bỏ qua các khung của chính
     * lớp này) — chỉ dùng cho log chẩn đoán.
     */
    private static String callerFrame() {
        return StackWalker.getInstance()
                .walk(frames -> frames
                        .filter(f -> !f.getClassName().equals(CallLifecycleService.class.getName()))
                        .limit(3)
                        .map(f -> f.getClassName().substring(f.getClassName().lastIndexOf('.') + 1)
                                + "." + f.getMethodName())
                        .reduce((a, b) -> a + " ← " + b)
                        .orElse("(không rõ)"));
    }

    private static String ringStopReason(String outcome) {
        return CallEntity.OUTCOME_MISSED.equals(outcome) ? "timeout"
                : CallEntity.OUTCOME_CANCELLED.equals(outcome) ? "cancelled"
                : "ended";
    }

    /** FR-008 1-1 callee bận: bản ghi ENDED(busy) + tin nhắn nhỡ cho người được gọi. */
    private void recordBusyCall(String callerId, ConversationEntity conversation,
                                String mediaType, String calleeId) {
        Instant now = Instant.now();
        var call = new CallEntity("call_" + UlidCreator.nextUlid(),
                conversation.getId(), callerId, mediaType, now);
        call.setStatus(CallEntity.STATUS_ENDED);
        call.setOutcome(CallEntity.OUTCOME_BUSY);
        call.setEndedAt(now);
        callRepo.save(call);
        participantRepo.save(new CallParticipantEntity(
                call.getId(), calleeId, CallParticipantEntity.STATE_MISSED));
        call.setMessageId(insertCallMessage(call, conversation, now));
        callRepo.save(call);
    }

    /** Chèn tin nhắn hệ thống lịch sử cuộc gọi qua pipeline message hiện có (FR-007). */
    private String insertCallMessage(CallEntity call, ConversationEntity conversation,
                                     Instant now) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(),
                conversation.getId(), call.getInitiatorId(), null,
                MessageContentType.CALL, callMessageText(call), now);
        message.setCallId(call.getId());
        message.setCallMediaType(call.getMediaType());
        message.setCallOutcome(call.getOutcome());
        message.setCallDurationSeconds(durationSeconds(call));
        message.setCallInitiatorId(call.getInitiatorId());
        messageRepo.jdbcSave(message);

        var initiator = userRepo.findById(call.getInitiatorId()).orElseThrow();
        var payload = messageService.buildPayload(
                        message, call.getInitiatorId(),
                        payloadTo(conversation, call.getInitiatorId()), List.of(), null, false)
                .withSenderName(initiator.displayName());
        outboxService.saveEvent(channelOf(conversation), payload);
        return message.getId();
    }

    private static Integer durationSeconds(CallEntity call) {
        if (call.getAnsweredAt() == null || call.getEndedAt() == null) {
            return null;
        }
        return (int) Duration.between(call.getAnsweredAt(), call.getEndedAt()).toSeconds();
    }

    /** Nhãn fallback tiếng Việt cho preview "tin cuối" và client cũ. */
    private static String callMessageText(CallEntity call) {
        String kind = CallEntity.MEDIA_VIDEO.equals(call.getMediaType())
                ? "Cuộc gọi video" : "Cuộc gọi thoại";
        Integer duration = durationSeconds(call);
        return switch (call.getOutcome()) {
            case CallEntity.OUTCOME_COMPLETED -> kind + " · " + formatDuration(duration);
            case CallEntity.OUTCOME_MISSED, CallEntity.OUTCOME_BUSY -> kind + " nhỡ";
            case CallEntity.OUTCOME_DECLINED -> kind + " bị từ chối";
            case CallEntity.OUTCOME_CANCELLED -> kind + " đã hủy";
            case CallEntity.OUTCOME_DISCONNECTED -> kind + " bị gián đoạn"
                    + (duration != null ? " · " + formatDuration(duration) : "");
            default -> kind;
        };
    }

    private static String formatDuration(Integer seconds) {
        if (seconds == null) {
            return "0:00";
        }
        return "%d:%02d".formatted(seconds / 60, seconds % 60);
    }

    // ===== Publish sự kiện realtime (contracts/realtime-events.md) =====

    private Map<String, Object> inviteEvent(CallEntity call, ConversationEntity conversation,
                                            User initiator, Instant now) {
        var initiatorInfo = new HashMap<String, Object>();
        initiatorInfo.put("id", initiator.id());
        initiatorInfo.put("displayName", initiator.displayName());
        AvatarDto avatar = AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER,
                initiator.avatarBaseKey(), initiator.avatarMime(), avatarProps.publicBaseUrl());
        if (avatar != null) {
            initiatorInfo.put("avatarUrl", avatar.mediumUrl());
        }
        var event = new HashMap<String, Object>();
        event.put("type", "call.invite");
        event.put("callId", call.getId());
        event.put("conversationId", conversation.getId());
        // Cuộc gọi DM đã mời thêm khách (>2 người) là nhóm ad-hoc: báo isRoom=true để
        // client áp đúng ngữ nghĩa "chỉ hết khi mọi người rời", không phải "một bên
        // rời là hết" của DM đúng 2 người.
        event.put("isRoom", isGroupCall(call));
        // Tên nhóm phải đi KÈM lời mời, không để client tự tra: khi app chạy nền,
        // UI cuộc gọi native dựng từ payload push và không đọc được danh sách hội
        // thoại — thiếu tên ở đây thì người nhận không biết mình đang được gọi vào
        // nhóm nào. Cũng là nguồn duy nhất cho khách được mời vào cuộc gọi mà
        // không phải thành viên nhóm (xem inviteParticipants).
        if (isGroupCall(call) && conversation.getName() != null) {
            event.put("conversationName", conversation.getName());
        }
        event.put("mediaType", call.getMediaType());
        event.put("initiator", initiatorInfo);
        event.put("at", now.toEpochMilli());
        return event;
    }

    private void publishRingStop(String userId, String callId, String reason) {
        outboxService.saveEvent(ChannelNames.system(userId), Map.of(
                "type", "call.ring.stop",
                "callId", callId,
                "reason", reason));
    }

    private void publishCallStatus(CallEntity call, ConversationEntity conversation) {
        var participants = participantRepo.findByKeyCallId(call.getId());
        List<String> joinedIds = participants.stream()
                .filter(p -> CallParticipantEntity.STATE_JOINED.equals(p.getState()))
                .map(CallParticipantEntity::getUserId)
                .toList();
        Map<String, Object> payload = Map.of(
                "type", "call.status",
                "callId", call.getId(),
                "status", call.getStatus(),
                "mediaType", call.getMediaType(),
                "participantCount", joinedIds.size(),
                "participantIds", joinedIds);
        outboxService.saveEvent(channelOf(conversation), payload);

        // Khách được mời ngoài hội thoại (mô hình Zalo) KHÔNG subscribe kênh hội
        // thoại → gửi thêm call.status vào kênh cá nhân system:{userId} để họ cập
        // nhật số người và nhận sự kiện kết thúc. Bỏ qua thành viên hội thoại (đã
        // nhận qua kênh trên) để tránh trùng.
        for (var participant : participants) {
            if (!CallParticipantEntity.STATE_JOINED.equals(participant.getState())
                    && !CallParticipantEntity.STATE_INVITED.equals(participant.getState())) {
                continue;
            }
            String userId = participant.getUserId();
            boolean isMember = memberRepo.existsById(
                    new ConversationMemberEntity.Key(conversation.getId(), userId));
            if (!isMember) {
                outboxService.saveEvent(ChannelNames.system(userId), payload);
            }
        }
    }

    // ===== Helpers dùng chung =====

    private CallDtos.JoinInfo joinInfo(CallEntity call, User user) {
        int joined = (int) countByState(call.getId(), CallParticipantEntity.STATE_JOINED);
        String token = tokenService.generateRoomJoinToken(
                user.id(), user.displayName(), call.livekitRoomName(), avatarUrl(user));
        return new CallDtos.JoinInfo(
                CallDtos.CallResponse.of(call, joined), livekitProps.wsUrl(), token);
    }

    /**
     * URL avatar (256px) của user để nhét vào metadata LiveKit — mỗi participant
     * tự mang avatar của mình. null khi user chưa có avatar → client fallback chữ cái.
     */
    private String avatarUrl(User user) {
        AvatarDto avatar = AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER,
                user.avatarBaseKey(), user.avatarMime(), avatarProps.publicBaseUrl());
        return avatar != null ? avatar.largeUrl() : null;
    }

    /** Cuộc gọi còn sống; đã kết thúc → 410 GONE CALL_ENDED (contract). */
    public CallEntity loadLiveCall(String callId) {
        var call = callRepo.findById(callId).orElseThrow(() ->
                ApiException.notFound("Cuộc gọi không tồn tại"));
        if (!call.isLive()) {
            throw new ApiException(HttpStatus.GONE, "CALL_ENDED", "Cuộc gọi đã kết thúc");
        }
        return call;
    }

    /**
     * Feature 018 — Trạng thái cuộc gọi theo id, trả cả khi đã ENDED (client cần
     * biết "đã kết thúc" để không đổ chuông từ push muộn — FR-003/018). Chỉ
     * thành viên hội thoại xem được (FR-017).
     */
    public CallDtos.CallResponse getCall(String userId, String callId) {
        var call = callRepo.findById(callId).orElseThrow(() ->
                ApiException.notFound("Cuộc gọi không tồn tại"));
        verifyCanJoin(userId, call);
        return CallDtos.CallResponse.of(call, joinedCount(callId));
    }

    /** Cuộc gọi sống của hội thoại — chỉ thành viên xem được (FR-017). */
    public CallEntity findLiveByConversation(String userId, String conversationId) {
        verifyMembership(userId, conversationId);
        return callRepo.findLiveByConversationId(conversationId).orElse(null);
    }

    public int joinedCount(String callId) {
        return (int) countByState(callId, CallParticipantEntity.STATE_JOINED);
    }

    private long countByState(String callId, String state) {
        return participantRepo.countByKeyCallIdAndState(callId, state);
    }

    private ConversationEntity resolveConversation(String userId, String conversationId,
                                                   String peerId) {
        if (conversationId != null && !conversationId.isBlank()) {
            return conversationRepo.findById(conversationId)
                    .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        }
        if (peerId != null && !peerId.isBlank()) {
            return dmProvisioning.getOrCreate(userId, peerId);
        }
        throw ApiException.badRequest("INVALID_REQUEST",
                "Cần conversationId hoặc peerId");
    }

    private void verifyMembership(String userId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.forbidden("NOT_A_MEMBER",
                    "Bạn không phải thành viên của cuộc hội thoại này");
        }
    }

    /**
     * Quyền vào cuộc gọi = thành viên hội thoại HOẶC khách được mời tường minh
     * (có bản ghi participant). Tách quyền vào cuộc gọi khỏi membership để mời
     * được người ngoài DM (mô hình Zalo).
     */
    private void verifyCanJoin(String userId, CallEntity call) {
        var memberKey = new ConversationMemberEntity.Key(call.getConversationId(), userId);
        if (memberRepo.existsById(memberKey)) {
            return;
        }
        var participantKey = new CallParticipantEntity.Key(call.getId(), userId);
        if (participantRepo.existsById(participantKey)) {
            return;
        }
        throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không được mời vào cuộc gọi này");
    }

    /** Người mời thêm phải đang trong cuộc gọi (state joined). */
    private void requireInCall(String userId, CallEntity call) {
        var participant = participantRepo
                .findById(new CallParticipantEntity.Key(call.getId(), userId))
                .orElse(null);
        if (participant == null
                || !CallParticipantEntity.STATE_JOINED.equals(participant.getState())) {
            throw ApiException.forbidden("NOT_IN_CALL",
                    "Bạn phải đang trong cuộc gọi để mời thêm người");
        }
    }

    /**
     * Cuộc gọi nhóm ⇔ hội thoại là room, HOẶC cuộc gọi DM đã mời thêm khách
     * (tổng participant > 2). Quy tắc "một bên rời là hết" chỉ áp cho DM đúng 2
     * người — khi đã thành nhóm ad-hoc thì chỉ kết thúc khi mọi người rời.
     */
    private boolean isGroupCall(CallEntity call) {
        if (conversationIsRoom(call.getConversationId())) {
            return true;
        }
        return participantRepo.findByKeyCallId(call.getId()).size() > 2;
    }

    private boolean conversationIsRoom(String conversationId) {
        return conversationRepo.findById(conversationId)
                .map(ConversationEntity::isRoom)
                .orElse(false);
    }

    private String channelOf(ConversationEntity conversation) {
        if (conversation.isRoom()) {
            return ChannelNames.room(conversation.getId());
        }
        List<ConversationMemberEntity> members =
                memberRepo.findByConversationId(conversation.getId());
        if (members.size() < 2) {
            return "chat:dm:" + conversation.getId();
        }
        return ChannelNames.dm(members.get(0).getUserId(), members.get(1).getUserId());
    }

    /** `to` của payload: room = conversationId; DM = userId người còn lại. */
    private String payloadTo(ConversationEntity conversation, String senderId) {
        if (conversation.isRoom()) {
            return conversation.getId();
        }
        return memberRepo.findByConversationId(conversation.getId()).stream()
                .map(ConversationMemberEntity::getUserId)
                .filter(id -> !id.equals(senderId))
                .findFirst()
                .orElse(senderId);
    }
}
