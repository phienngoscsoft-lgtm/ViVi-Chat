package com.example.chat.chat.poll;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.RoomPermission;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.common.outbox.OutboxService;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Feature Bình chọn — tạo poll, bỏ phiếu, đóng poll. Tạo poll sẽ đẩy 1 tin
 * nhắn card (content_type=poll) vào hội thoại; mỗi thay đổi phiếu/đóng poll
 * phát realtime {@code poll.updated} qua outbox để client cập nhật kết quả.
 */
@Service
public class PollService {

    private static final int MIN_OPTIONS = 2;
    private static final int MAX_OPTIONS = 10;

    /** Trần số bình chọn trả về cho Bảng tin hội thoại. */
    private static final int BOARD_POLL_LIMIT = 50;

    private final PollRepository pollRepo;
    private final PollOptionRepository optionRepo;
    private final PollVoteRepository voteRepo;
    private final PollQueryService pollQueryService;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final MessageService messageService;
    private final OutboxService outboxService;
    private final DmProvisioningService dmProvisioning;
    private final RoomAccessGuard roomAccessGuard;
    private final RoomHistoryVisibility historyVisibility;

    public PollService(PollRepository pollRepo,
                       PollOptionRepository optionRepo,
                       PollVoteRepository voteRepo,
                       PollQueryService pollQueryService,
                       ConversationRepository conversationRepo,
                       ConversationMemberRepository memberRepo,
                       MessageService messageService,
                       OutboxService outboxService,
                       DmProvisioningService dmProvisioning,
                       RoomAccessGuard roomAccessGuard,
                       RoomHistoryVisibility historyVisibility) {
        this.pollRepo = pollRepo;
        this.optionRepo = optionRepo;
        this.voteRepo = voteRepo;
        this.pollQueryService = pollQueryService;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.messageService = messageService;
        this.outboxService = outboxService;
        this.dmProvisioning = dmProvisioning;
        this.roomAccessGuard = roomAccessGuard;
        this.historyVisibility = historyVisibility;
    }

    @Transactional
    public DmDtos.MessagePayload createPoll(String creatorId, PollDtos.CreatePollRequest req) {
        ConversationEntity conversation = resolveConversation(creatorId, req.conversationId(), req.peerId());
        verifyMembership(creatorId, conversation.getId());
        roomAccessGuard.verifyPermission(creatorId, conversation.getId(), RoomPermission.CREATE_POLL);

        List<String> options = normalizeOptions(req.options());
        boolean allowMultiple = req.allowMultiple() != null && req.allowMultiple();

        String pollId = "poll_" + UlidCreator.nextUlid();
        Instant now = Instant.now();
        pollRepo.save(new PollEntity(
                pollId, conversation.getId(), creatorId, req.question().trim(),
                allowMultiple, false, now, now));

        int position = 0;
        for (String text : options) {
            optionRepo.save(new PollOptionEntity(
                    "popt_" + UlidCreator.nextUlid(), pollId, text, position++));
        }

        // Tạo tin nhắn card poll (content_type=poll) — reuse pipeline persist.
        DmDtos.SendMessageRequest sendReq = new DmDtos.SendMessageRequest(
                null, null, null, null, null, null, null, null, pollId, null, null);
        MessageService.Persisted persisted =
                messageService.persist(conversation.getId(), creatorId, sendReq);
        DmDtos.MessagePayload payload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        persisted.message(), creatorId,
                        getToField(conversation, creatorId), List.of(), persisted.parent(), false),
                creatorId);
        outboxService.saveEvent(getChannelName(conversation), payload);
        return payload;
    }

    @Transactional
    public PollDtos.PollRef vote(String userId, String pollId, List<String> optionIds) {
        // Khoá dòng poll trước bước "xoá phiếu cũ → chèn phiếu mới" (P6).
        PollEntity poll = pollRepo.findByIdForUpdate(pollId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy bình chọn"));
        if (poll.isClosed()) {
            throw ApiException.badRequest("POLL_CLOSED", "Bình chọn đã đóng");
        }
        ConversationEntity conversation = conversationRepo.findById(poll.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        verifyMembership(userId, conversation.getId());

        List<String> requested = optionIds == null ? List.of()
                : new LinkedHashSet<>(optionIds).stream().toList();
        if (!poll.isAllowMultiple() && requested.size() > 1) {
            throw ApiException.badRequest("SINGLE_CHOICE_ONLY",
                    "Bình chọn này chỉ cho phép chọn 1 phương án");
        }
        // Mọi optionId phải thuộc poll — chống bỏ phiếu chéo poll.
        Set<String> validOptionIds = optionRepo.findByPollIdOrderByPositionAsc(pollId).stream()
                .map(PollOptionEntity::getId)
                .collect(java.util.stream.Collectors.toSet());
        for (String optionId : requested) {
            if (!validOptionIds.contains(optionId)) {
                throw ApiException.badRequest("INVALID_OPTION",
                        "Phương án không thuộc bình chọn này");
            }
        }

        // Thay toàn bộ phiếu cũ của user bằng lựa chọn mới (idempotent).
        voteRepo.deleteByPollIdAndUserId(pollId, userId);
        Instant now = Instant.now();
        for (String optionId : requested) {
            voteRepo.save(new PollVoteEntity(optionId, userId, pollId, now));
        }
        poll.setUpdatedAt(now);
        pollRepo.save(poll);

        PollDtos.PollRef ref = pollQueryService.buildRef(pollId);
        publishPollUpdated(conversation, ref);
        return ref;
    }

    @Transactional
    public PollDtos.PollRef close(String userId, String pollId) {
        PollEntity poll = pollRepo.findById(pollId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy bình chọn"));
        ConversationEntity conversation = conversationRepo.findById(poll.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        roomAccessGuard.verifyCreatorOrRoomAdmin(userId, poll.getCreatorId(), conversation,
                "Chỉ người tạo bình chọn hoặc quản trị viên được phép thực hiện thao tác này");

        if (!poll.isClosed()) {
            poll.setClosed(true);
            poll.setUpdatedAt(Instant.now());
            pollRepo.save(poll);
        }
        PollDtos.PollRef ref = pollQueryService.buildRef(pollId);
        publishPollUpdated(conversation, ref);
        return ref;
    }

    private void publishPollUpdated(ConversationEntity conversation, PollDtos.PollRef ref) {
        outboxService.saveEvent(getChannelName(conversation), Map.of(
                "type", "poll.updated",
                "poll", ref,
                "at", Instant.now().toEpochMilli()));
    }

    private List<String> normalizeOptions(List<String> raw) {
        List<String> options = raw == null ? List.of()
                : raw.stream()
                        .filter(s -> s != null && !s.isBlank())
                        .map(String::trim)
                        .toList();
        if (options.size() < MIN_OPTIONS || options.size() > MAX_OPTIONS) {
            throw ApiException.badRequest("INVALID_OPTIONS",
                    "Bình chọn cần " + MIN_OPTIONS + " đến " + MAX_OPTIONS + " phương án");
        }
        return options;
    }

    /**
     * Bình chọn của một hội thoại cho Bảng tin hội thoại, mới nhất trước.
     *
     * Trần {@link #BOARD_POLL_LIMIT} mục: bảng tin là nơi xem nhanh những gì
     * đang diễn ra, không phải trang lưu trữ toàn bộ lịch sử.
     */
    @Transactional(readOnly = true)
    public List<PollDtos.PollRef> listPollsForBoard(String userId, String conversationId, String peerId) {
        ConversationEntity conversation = resolveConversation(userId, conversationId, peerId);
        verifyMembership(userId, conversation.getId());

        // FR-020a — bình chọn tạo trước mốc tham gia cũng bị ẩn.
        Instant visibleFrom = historyVisibility.visibleFrom(userId, conversation);

        return pollRepo
                .findByConversationIdOrderByCreatedAtDesc(conversation.getId(), Limit.of(BOARD_POLL_LIMIT))
                .stream()
                .filter(poll -> visibleFrom == null || poll.getCreatedAt().isAfter(visibleFrom))
                .map(poll -> pollQueryService.buildRef(poll.getId()))
                .filter(java.util.Objects::nonNull)
                .toList();
    }

    private ConversationEntity resolveConversation(String userId, String conversationId, String peerId) {
        if (conversationId != null && !conversationId.isBlank()) {
            return conversationRepo.findById(conversationId)
                    .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        }
        if (peerId != null && !peerId.isBlank()) {
            return dmProvisioning.getOrCreate(userId, peerId);
        }
        throw ApiException.badRequest("INVALID_REQUEST", "Either conversationId or peerId must be provided");
    }

    private void verifyMembership(String userId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không phải thành viên của cuộc hội thoại này");
        }
    }

    private String getChannelName(ConversationEntity conversation) {
        if (conversation.isRoom()) {
            return ChannelNames.room(conversation.getId());
        }
        List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
        if (members.size() < 2) return "chat:dm:" + conversation.getId();
        return ChannelNames.dm(members.get(0).getUserId(), members.get(1).getUserId());
    }

    private String getToField(ConversationEntity conversation, String senderId) {
        if (conversation.isRoom()) {
            return conversation.getId();
        }
        List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
        return members.stream()
                .map(ConversationMemberEntity::getUserId)
                .filter(id -> !id.equals(senderId))
                .findFirst()
                .orElse(senderId);
    }
}
