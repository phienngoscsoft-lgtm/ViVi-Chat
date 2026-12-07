package com.example.chat.chat.dm;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.bookmark.MessageBookmarkRepository;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.conversation.ConversationSummaryRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.linkpreview.LinkPreviewService;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageHistoryWindow;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.pin.PinDtos;
import com.example.chat.chat.pin.PinService;
import com.example.chat.chat.reaction.ReactionDtos;
import com.example.chat.chat.reaction.ReactionService;
import com.example.chat.common.ApiException;
import com.example.chat.common.realtime.RealtimeEvents;
import com.example.chat.user.UserRepository;
import java.time.Instant;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import reactor.core.publisher.Mono;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.common.task.BackgroundTaskService;
import com.example.chat.chat.linkpreview.LinkPreviewTaskPayload;

@Service
public class DmService {
    private static final int MAX_HISTORY_LIMIT = 100;
    private static final int DEFAULT_HISTORY_LIMIT = 50;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final MessageRepository messageRepo;
    private final UserRepository userRepo;
    private final CentrifugoClient centrifugo;
    private final ReactionService reactionService;
    private final PinService pinService;
    private final MessageBookmarkRepository bookmarkRepo;
    private final LinkPreviewService linkPreviewService;
    private final MessageService messageService;
    private final OutboxService outboxService;
    private final BackgroundTaskService backgroundTaskService;
    private final DmProvisioningService dmProvisioning;
    private final ConversationSummaryRepository summaryRepo;

    public DmService(ConversationRepository conversationRepo, ConversationMemberRepository memberRepo, MessageRepository messageRepo, UserRepository userRepo, CentrifugoClient centrifugo, ReactionService reactionService, PinService pinService, MessageBookmarkRepository bookmarkRepo, LinkPreviewService linkPreviewService, MessageService messageService, OutboxService outboxService, BackgroundTaskService backgroundTaskService, DmProvisioningService dmProvisioning, ConversationSummaryRepository summaryRepo) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.messageRepo = messageRepo;
        this.userRepo = userRepo;
        this.centrifugo = centrifugo;
        this.reactionService = reactionService;
        this.pinService = pinService;
        this.bookmarkRepo = bookmarkRepo;
        this.linkPreviewService = linkPreviewService;
        this.messageService = messageService;
        this.outboxService = outboxService;
        this.backgroundTaskService = backgroundTaskService;
        this.dmProvisioning = dmProvisioning;
        this.summaryRepo = summaryRepo;
    }

    @Transactional
    public Mono<DmDtos.MessagePayload> send(String senderId, String peerId, DmDtos.SendMessageRequest req) {
        if (senderId.equals(peerId)) {
            throw ApiException.badRequest("INVALID_PEER", "Cannot DM yourself");
        }
        var peer = this.userRepo.findById(peerId).orElseThrow(() -> ApiException.notFound("Peer not found"));
        if (!peer.isActive()) {
            // Tin gửi đi sẽ không bao giờ có người đọc — người bị khoá không mở được
            // app. Chặn ở đây để người gửi biết ngay, thay vì nói vào chỗ trống.
            // Lịch sử hội thoại cũ vẫn xem được bình thường; mở khoá là gửi lại được.
            throw ApiException.forbidden("PEER_DEACTIVATED",
                    "Tài khoản này đã bị khoá nên không nhận được tin nhắn mới.");
        }
        String dmKey = ChannelNames.dmKey(senderId, peerId);
        var existingConv = this.conversationRepo.findByDmKey(dmKey);
        boolean isNew = !existingConv.isPresent();
        List<String> notifyMembers = isNew ? List.of() : this.summaryRepo.findMembersWithoutVisibleMessages(existingConv.get().getId());

        PersistedDm persistedDm = this.persistDmMessage(senderId, peerId, req);
        DmDtos.MessagePayload persisted = persistedDm.payload();
        if (persistedDm.replayed()) {
            // Gửi lại cùng clientMessageId: realtime, notify, link preview đã chạy ở
            // lần lưu đầu — phát lại là người nhận thấy tin/thông báo trùng.
            return Mono.just(persisted.withSenderName(resolveSenderName(senderId)));
        }
        String channel = ChannelNames.dm(senderId, peerId);
        if (persisted.linkPreview() == null) {
            String firstUrl;
            String string = firstUrl = persisted.id() == null ? null : (String)this.messageRepo.jdbcFindById(persisted.id()).map(MessageEntity::getFirstUrl).orElse(null);
            if (firstUrl != null) {
                this.backgroundTaskService.enqueue("LINK_PREVIEW", new LinkPreviewTaskPayload(persisted.id(), firstUrl, channel));
            }
        }

        // Gắn tên hiển thị người gửi vào payload broadcast để client hiện đúng tên
        // trong thông báo hệ thống (native toast) ngay cả khi hội thoại chưa có
        // trong danh sách cục bộ — nếu không client phải fallback về userId thô.
        String senderName = resolveSenderName(senderId);

        // Save event to outbox instead of publishing directly in request thread
        this.outboxService.saveEvent(channel, persisted.withSenderName(senderName));

        if (isNew) {
            String conversationId = this.dmProvisioning.getOrCreate(senderId, peerId).getId();
            this.outboxService.saveEvent("system:" + senderId, Map.of(
                "type", "conversation.joined",
                "conversationId", conversationId,
                "peerId", peerId,
                "at", Instant.now().toEpochMilli()
            ));

            this.outboxService.saveEvent("system:" + peerId, Map.of(
                "type", "conversation.joined",
                "conversationId", conversationId,
                "peerId", senderId,
                "at", Instant.now().toEpochMilli()
            ));

            // Tin đầu tiên của DM: người nhận chưa subscribe kênh chat:dm nên sẽ lỡ tin qua
            // realtime thường. Báo qua kênh system (luôn được subscribe) để họ hiện thông báo
            // in-app ngay. Chỉ gửi cho người nhận (peer); người gửi không cần.
            this.outboxService.saveEvent("system:" + peerId, RealtimeEvents.messageNotify(
                    conversationId, false, senderId, senderName,
                    persisted.id(), persisted.contentType(), persisted.previewText(),
                    persisted.attachment() != null ? persisted.attachment().name() : null));
        } else {
            for (String notifyPeerId : notifyMembers) {
                if (notifyPeerId.equals(senderId)) {
                    // Người gửi vừa gửi tin nhắn nhưng lại không có cuộc trò chuyện trong list (đã xoá trước đó).
                    // Bắn 'conversation.joined' để bắt client sync lại list giống hệt lúc tạo mới.
                    this.outboxService.saveEvent("system:" + senderId, Map.of(
                        "type", "conversation.joined",
                        "conversationId", existingConv.get().getId(),
                        "peerId", peerId,
                        "at", Instant.now().toEpochMilli()
                    ));
                } else {
                    // Người nhận đã từng có DM nhưng xoá cuộc trò chuyện -> không còn subcribe kênh chat.
                    // Phải gửi message.notify qua system để ép tải lại (giống hệt logic isNew).
                    this.outboxService.saveEvent("system:" + notifyPeerId, RealtimeEvents.messageNotify(
                            existingConv.get().getId(), false, senderId, senderName,
                            persisted.id(), persisted.contentType(), persisted.previewText(),
                            persisted.attachment() != null ? persisted.attachment().name() : null));
                }
            }
        }
        return Mono.just(persisted);
    }

    @Transactional
    public DmDtos.HistoryResponse history(String userId, String peerId, Integer limit, String before) {
        return history(userId, peerId, limit, before, null);
    }

    /**
     * Lịch sử DM. Hai chế độ loại trừ nhau:
     * <ul>
     *   <li>{@code before} — phân trang lùi thông thường (mặc định).</li>
     *   <li>{@code until} — "nhảy tới tin": trả liền một mạch từ tin mốc tới tin
     *       mới nhất để client mở bookmark / kết quả tìm kiếm bằng MỘT request
     *       thay vì lặp phân trang. Trần {@link MessageHistoryWindow#JUMP_WINDOW_MAX}
     *       tin; vượt trần thì tin mốc không nằm trong kết quả và client tự lùi tiếp.</li>
     * </ul>
     */
    @Transactional
    public DmDtos.HistoryResponse history(String userId, String peerId, Integer limit, String before, String until) {
        String nextBefore;
        if (userId.equals(peerId)) {
            throw ApiException.badRequest("INVALID_PEER", "Cannot DM yourself");
        }
        this.userRepo.findById(peerId).orElseThrow(() -> ApiException.notFound("Peer not found"));
        int pageSize = this.clampLimit(limit);
        String dmKey = ChannelNames.dmKey(userId, peerId);
        ConversationEntity conversation = this.conversationRepo.findByDmKey(dmKey).orElse(null);
        if (conversation == null) {
            return new DmDtos.HistoryResponse(List.of(), List.of(), null, false);
        }

        // KHÔNG đánh dấu đã đọc ở đây. Lấy lịch sử là thao tác ĐỌC DỮ LIỆU thuần;
        // gộp mark-read vào đây khiến prefetch ngầm (FE tải trước top hội thoại)
        // vô tình xoá unread hàng loạt sau mỗi lần reload. Đánh dấu đã đọc chỉ qua
        // POST /api/conversations/{id}/read khi user thực sự mở hội thoại.
        MessageHistoryWindow.Page window = MessageHistoryWindow.load(
                messageRepo, conversation.getId(), userId, before, until,
                null /* DM không có cấu hình nhóm nên không giới hạn lịch sử */, pageSize);
        Instant beforeTimestamp = window.beforeTimestamp();
        boolean hasMore = window.hasMore();
        List<MessageEntity> page = window.rows();
        Map<String, List<ReactionDtos.ReactionView>> reactionsByMsg = this.reactionService.snapshot(page.stream().map(MessageEntity::getId).toList());
        HashMap<String, Boolean> recalledById = new HashMap<String, Boolean>();
        for (MessageEntity m2 : page) {
            recalledById.put(m2.getId(), m2.isRecalled());
        }
        List<String> parentIds = page.stream().map(MessageEntity::getReplyToMessageId).filter(id -> id != null && !id.isBlank()).distinct().toList();
        HashMap<String, MessageEntity> parents = new HashMap<String, MessageEntity>();
        if (!parentIds.isEmpty()) {
            for (MessageEntity p : this.messageRepo.jdbcFindAllById(parentIds)) {
                parents.put(p.getId(), p);
            }
        }
        java.util.Set<String> bookmarkedIds = page.isEmpty() ? java.util.Collections.emptySet() : new HashSet<String>(this.bookmarkRepo.findBookmarkedMessageIds(userId, page.stream().map(MessageEntity::getId).toList()));
        List<DmDtos.MessagePayload> items = page.stream().map(m -> {
            MessageEntity parent = m.getReplyToMessageId() == null ? null : (MessageEntity)parents.get(m.getReplyToMessageId());
            return this.toPayload((MessageEntity)m, userId, peerId, reactionsByMsg.getOrDefault(m.getId(), List.of()), parent, bookmarkedIds.contains(m.getId()));
        }).toList();
        nextBefore = hasMore ? page.get(page.size() - 1).getId() : null;
        List<PinDtos.PinEventDto> pinEvents = page.isEmpty() ? List.of() : this.pinService.eventsInWindow(conversation.getId(), page.get(page.size() - 1).getCreatedAt(), beforeTimestamp);
        return new DmDtos.HistoryResponse(items, pinEvents, nextBefore, hasMore);
    }

    private record PersistedDm(DmDtos.MessagePayload payload, boolean replayed) {}

    @Transactional
    protected PersistedDm persistDmMessage(String senderId, String peerId, DmDtos.SendMessageRequest req) {
        ConversationEntity conversation = this.dmProvisioning.getOrCreate(senderId, peerId);
        MessageService.Persisted persisted = this.messageService.persist(conversation.getId(), senderId, req);
        DmDtos.MessagePayload payload = this.toPayload(persisted.message(), senderId, peerId, List.of(), persisted.parent(), false);
        return new PersistedDm(payload, persisted.replayed());
    }

    private String resolveSenderName(String senderId) {
        return this.userRepo.findById(senderId)
                .map(u -> u.displayName()).orElse("Ai đó");
    }

    private DmDtos.MessagePayload toPayload(MessageEntity m, String viewerId, String peerId, List<ReactionDtos.ReactionView> reactions, MessageEntity parent, boolean isBookmarked) {
        String to = m.getSenderId().equals(viewerId) ? peerId : viewerId;
        return this.messageService.buildPayload(m, viewerId, to, reactions, parent, isBookmarked);
    }

    private int clampLimit(Integer limit) {
        if (limit == null || limit <= 0) {
            return 50;
        }
        return Math.min(limit, 100);
    }
}
