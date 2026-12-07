package com.example.chat.chat.room;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.chat.bookmark.MessageBookmarkRepository;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationSummaryRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.linkpreview.LinkPreviewTaskPayload;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageHistoryWindow;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.reaction.ReactionDtos;
import com.example.chat.chat.reaction.ReactionService;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.common.realtime.RealtimeEvents;
import com.example.chat.common.task.BackgroundTaskService;
import com.example.chat.config.AppProperties;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;

/**
 * Feature 014 — Gửi và đọc tin nhắn trong room.
 * Tách khỏi {@link RoomService} theo BE-01; phần persist tin dùng chung
 * {@link MessageService} (chung pipeline với DM), authz dùng {@link RoomAccessGuard}.
 */
@Service
public class RoomMessageService {

    private final int defaultHistoryLimit;
    private final int maxHistoryLimit;

    private final ConversationMemberRepository memberRepo;
    private final MessageRepository messageRepo;
    private final MessageService messageService;
    private final MessageBookmarkRepository bookmarkRepo;
    private final BackgroundTaskService backgroundTaskService;
    private final OutboxService outboxService;
    private final UserRepository userRepo;
    private final RoomAccessGuard accessGuard;
    private final ReactionService reactionService;
    private final RoomHistoryVisibility historyVisibility;
    private final ConversationSummaryRepository summaryRepo;
    private final AvatarProperties avatarProperties;

    public RoomMessageService(ConversationMemberRepository memberRepo,
                              MessageRepository messageRepo,
                              MessageService messageService,
                              MessageBookmarkRepository bookmarkRepo,
                              BackgroundTaskService backgroundTaskService,
                              OutboxService outboxService,
                              UserRepository userRepo,
                              RoomAccessGuard accessGuard,
                              ReactionService reactionService,
                              RoomHistoryVisibility historyVisibility,
                              ConversationSummaryRepository summaryRepo,
                              AvatarProperties avatarProperties,
                              AppProperties appProperties) {
        this.memberRepo = memberRepo;
        this.messageRepo = messageRepo;
        this.messageService = messageService;
        this.bookmarkRepo = bookmarkRepo;
        this.backgroundTaskService = backgroundTaskService;
        this.outboxService = outboxService;
        this.userRepo = userRepo;
        this.accessGuard = accessGuard;
        this.reactionService = reactionService;
        this.historyVisibility = historyVisibility;
        this.summaryRepo = summaryRepo;
        this.avatarProperties = avatarProperties;

        var roomCfg = appProperties.room() != null ? appProperties.room() : AppProperties.defaultRoom();
        this.defaultHistoryLimit = roomCfg.defaultHistoryLimit();
        this.maxHistoryLimit = roomCfg.maxHistoryLimit();
    }

    /**
     * Feature 014 — Gửi tin nhắn vào room. Verify membership trước, delegate
     * phần persist sang {@link MessageService}, publish kênh chat:room:{id}.
     * Trigger link preview fetch ASYNC (reuse pattern từ DmService).
     */
    @Transactional
    public Mono<DmDtos.MessagePayload> sendMessage(String senderId, String roomId,
                                                   DmDtos.SendMessageRequest req) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyMembership(senderId, roomId);
        // Feature 029 FR-013 — chặn TRƯỚC khi persist, nên tin bị từ chối không
        // để lại dấu vết nào trong CSDL. Chặn mọi loại tin: chữ, ảnh, tệp, nhãn
        // dán, chuyển tiếp — vì mọi loại đều đi qua đúng đường này.
        accessGuard.verifyPermission(senderId, roomId, RoomPermission.SEND_MESSAGE);

        // Kiểm tra TRƯỚC khi persist: room chưa có tin nào của người dùng (chỉ có tin
        // hệ thống "Nhóm đã được tạo") → tin sắp gửi là tin đầu tiên của nhóm.
        boolean isFirstMessage = !messageRepo.hasUserMessages(roomId);

        // Kiểm tra những người nhận hiện không có nhóm này trong danh sách hiển thị
        // (do vừa tạo nhóm chưa có tin nào, hoặc họ đã chọn xoá/ẩn cuộc trò chuyện).
        List<String> notifyMembers = new java.util.ArrayList<>(summaryRepo.findMembersWithoutVisibleMessages(roomId));
        
        if (isFirstMessage) {
            // Tin đầu tiên của nhóm: các thành viên có thể chưa subscribe kênh chat:room nên sẽ
            // lỡ tin qua realtime thường. Báo qua kênh cá nhân system (luôn được subscribe) để họ
            // hiện thông báo in-app ngay. Gửi cho mọi thành viên trừ người gửi.
            memberRepo.findByConversationId(roomId).forEach(m -> {
                if (!m.getUserId().equals(senderId) && !notifyMembers.contains(m.getUserId())) {
                    notifyMembers.add(m.getUserId());
                }
            });
        }

        var persisted = messageService.persist(roomId, senderId, req);
        // Gắn tên hiển thị + avatar người gửi để client render preview
        // "<sender>: <text>" trong danh sách hội thoại và vẽ thông báo hệ thống
        // với đúng mặt người gửi ngay khi tin đến, không phải chờ load members.
        var payload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        persisted.message(), senderId, roomId, List.of(),
                        persisted.parent(), false),
                senderId)
                .withSenderRole(roleOf(senderId, roomId));
        if (persisted.replayed()) {
            // Gửi lại cùng clientMessageId: realtime, link preview, notify đã chạy ở
            // lần lưu đầu — phát lại là thành viên nhận tin/thông báo trùng.
            return Mono.just(payload);
        }
        var channel = ChannelNames.room(roomId);

        // Feature 017 — trigger link preview ASYNC nếu tin có URL.
        if (payload.linkPreview() == null && persisted.message().getFirstUrl() != null) {
            backgroundTaskService.enqueue("LINK_PREVIEW", new LinkPreviewTaskPayload(
                    persisted.message().getId(),
                    persisted.message().getFirstUrl(),
                    channel));
        }

        // Save event to outbox instead of publishing directly in request thread
        outboxService.saveEvent(channel, payload);

        notifyInvisibleMembers(roomId, senderId, payload, notifyMembers);

        return Mono.just(payload);
    }

    /**
     * History tin nhắn của room. Verify membership + cursor pagination.
     * Reuse {@link MessageRepository#findHistoryHead} —
     * filter recall/deleted/hide-for-me đã handle ở native query.
     */
    @Transactional
    public List<DmDtos.MessagePayload> history(String callerId, String roomId,
                                                String before, Integer limit) {
        return history(callerId, roomId, before, limit, null);
    }

    /**
     * Như trên, thêm chế độ "nhảy tới tin" qua {@code until}: trả liền một mạch
     * từ tin mốc tới tin mới nhất (trần {@link MessageHistoryWindow#JUMP_WINDOW_MAX})
     * để client mở bookmark / kết quả tìm kiếm bằng MỘT request.
     */
    @Transactional
    public List<DmDtos.MessagePayload> history(String callerId, String roomId,
                                                String before, Integer limit, String until) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyMembership(callerId, roomId);

        // Response room là mảng thuần (không có cờ hasMore) — client suy "còn tin
        // cũ hơn" từ số lượng trả về, nên trang luôn cắt đúng pageSize.
        int pageSize = clampLimit(limit);
        Instant visibleFrom = historyVisibility.visibleFrom(callerId, roomId);
        var rows = MessageHistoryWindow.load(
                messageRepo, roomId, callerId, before, until, visibleFrom, pageSize).rows();

        // KHÔNG đánh dấu đã đọc ở đây. Lấy lịch sử là thao tác ĐỌC DỮ LIỆU thuần;
        // gộp mark-read vào đây khiến prefetch ngầm (FE tải trước top hội thoại)
        // vô tình xoá unread hàng loạt sau mỗi lần reload. Đánh dấu đã đọc chỉ qua
        // POST /api/conversations/{id}/read khi user thực sự mở hội thoại.

        List<String> messageIds = rows.stream().map(MessageEntity::getId).toList();

        java.util.Set<String> bookmarkedIds = rows.isEmpty() ? java.util.Collections.emptySet()
                : new java.util.HashSet<>(bookmarkRepo.findBookmarkedMessageIds(callerId, messageIds));

        // Reactions phải đi kèm history: client hydrate badge từ payload này, nếu
        // thiếu thì mọi biểu cảm đã thả biến mất sau khi mở lại nhóm (DM đã làm
        // đúng từ đầu — xem DmService#history).
        Map<String, List<ReactionDtos.ReactionView>> reactionsByMessageId =
                reactionService.snapshot(messageIds);

        // Feature 029 — nạp vai trò MỘT lần cho cả trang thay vì mỗi tin một truy
        // vấn: nhóm 100 thành viên với trang 50 tin sẽ thành 50 truy vấn thừa.
        Map<String, String> roleByUserId = rolesOf(roomId);
        Map<String, com.example.chat.user.User> formerMembers =
                formerMembersById(rows, roleByUserId.keySet());
        var quotesOfHiddenMessages = hiddenQuoteSources(rows, visibleFrom);

        return rows.stream()
                .map(m -> messageService.buildPayload(
                        m, callerId, roomId,
                        reactionsByMessageId.getOrDefault(m.getId(), List.of()),
                        null, bookmarkedIds.contains(m.getId()))
                        .withSenderRole(roleByUserId.get(m.getSenderId())))
                .map(payload -> withFormerMemberIdentity(payload, formerMembers.get(payload.from())))
                .map(payload -> quotesOfHiddenMessages.contains(payload.id())
                        ? payload.withReplyTo(null)
                        : payload)
                .toList();
    }

    /**
     * Feature 029 FR-020 — Id của những tin mà <b>trích dẫn trả lời</b> phải bị
     * gỡ: chúng trả lời một tin nằm trước mốc tham gia của người xem.
     *
     * <p>Trích đoạn được chụp và lưu ngay lúc gửi, nên một tin mới hoàn toàn hợp
     * lệ vẫn có thể mang theo nguyên văn nội dung cũ. Đây là lối rò không lộ ra
     * ở bất kỳ truy vấn lịch sử nào.
     */
    private java.util.Set<String> hiddenQuoteSources(List<MessageEntity> rows, Instant visibleFrom) {
        if (visibleFrom == null) {
            return java.util.Set.of();
        }
        var parentIds = rows.stream()
                .map(MessageEntity::getReplyToMessageId)
                .filter(id -> id != null && !id.isBlank())
                .distinct()
                .toList();
        if (parentIds.isEmpty()) {
            return java.util.Set.of();
        }
        var hiddenParentIds = messageRepo.jdbcFindAllById(parentIds).stream()
                .filter(parent -> !parent.getCreatedAt().isAfter(visibleFrom))
                .map(MessageEntity::getId)
                .collect(java.util.stream.Collectors.toSet());

        return rows.stream()
                .filter(m -> hiddenParentIds.contains(m.getReplyToMessageId()))
                .map(MessageEntity::getId)
                .collect(java.util.stream.Collectors.toSet());
    }

    /** Vai trò hiện tại của mọi thành viên trong nhóm, theo userId. */
    private Map<String, String> rolesOf(String roomId) {
        return memberRepo.findByConversationId(roomId).stream()
                .collect(java.util.stream.Collectors.toMap(
                        ConversationMemberEntity::getUserId,
                        ConversationMemberEntity::getRole));
    }

    /**
     * Những người gửi trong trang này mà nay đã RỜI nhóm, theo userId.
     *
     * <p>Client dựng tên và ảnh đại diện từ danh sách thành viên, nên người đã
     * rời nhóm rơi về userId thô ("u_01M0M55Q…") trên mọi tin cũ của họ. Payload
     * lịch sử cố ý không mang danh tính người gửi ({@code withSenderIdentity}
     * chỉ dùng cho realtime) vì tra từng tin là một truy vấn mỗi dòng — ở đây
     * chỉ tra đúng những người không còn trong nhóm, một lượt, và thường là
     * không ai.
     *
     * @param currentMemberIds userId của thành viên hiện tại, đã có sẵn từ
     *                         {@link #rolesOf(String)} nên không truy vấn lại
     */
    private Map<String, com.example.chat.user.User> formerMembersById(
            List<MessageEntity> rows, java.util.Set<String> currentMemberIds) {
        var formerMemberIds = rows.stream()
                .map(MessageEntity::getSenderId)
                .filter(senderId -> !currentMemberIds.contains(senderId))
                .collect(java.util.stream.Collectors.toSet());
        if (formerMemberIds.isEmpty()) {
            return Map.of();
        }
        return userRepo.findAllById(formerMemberIds).stream()
                .collect(java.util.stream.Collectors.toMap(
                        com.example.chat.user.User::id, user -> user));
    }

    /** Gắn tên + ảnh đại diện của một người đã rời nhóm; null thì trả nguyên payload. */
    private DmDtos.MessagePayload withFormerMemberIdentity(
            DmDtos.MessagePayload payload, com.example.chat.user.User formerMember) {
        if (formerMember == null) {
            return payload;
        }
        return payload
                .withSenderName(formerMember.displayName())
                .withSenderAvatar(AvatarDto.ofNullable(
                        AvatarTrashEntity.SCOPE_USER,
                        formerMember.avatarBaseKey(),
                        formerMember.avatarMime(),
                        avatarProperties.publicBaseUrl()));
    }

    /** Vai trò của một người gửi; null khi họ đã rời nhóm. */
    private String roleOf(String userId, String roomId) {
        return memberRepo.findById(new ConversationMemberEntity.Key(roomId, userId))
                .map(ConversationMemberEntity::getRole)
                .orElse(null);
    }

    /**
     * Báo qua kênh cá nhân system (luôn được subscribe) cho những người dùng hiện
     * không có nhóm này trong danh sách hiển thị (do nhóm mới chưa có tin, hoặc họ
     * đã xoá cuộc trò chuyện). Kênh system sẽ ép client hiện thông báo in-app
     * và tải lại danh sách.
     */
    private void notifyInvisibleMembers(String roomId, String senderId, DmDtos.MessagePayload payload, List<String> notifyMembers) {
        if (notifyMembers.isEmpty()) return;
        String senderName = userRepo.findById(senderId)
                .map(u -> u.displayName()).orElse("Ai đó");
        for (String memberId : notifyMembers) {
            if (memberId.equals(senderId)) {
                // Người gửi vừa gửi tin nhắn nhưng lại không có nhóm trong list (đã xoá trước đó).
                // Bắn 'room.joined' để bắt client sync lại list giống hệt lúc tạo mới.
                outboxService.saveEvent("system:" + memberId, Map.of(
                        "type", "room.joined",
                        "conversationId", roomId,
                        "userId", memberId,
                        "at", Instant.now().toEpochMilli()
                ));
            } else {
                outboxService.saveEvent("system:" + memberId, RealtimeEvents.messageNotify(
                        roomId, true, senderId, senderName,
                        payload.id(), payload.contentType(), payload.previewText(),
                        payload.attachment() != null ? payload.attachment().name() : null,
                        payload.mentionedUserIds(), payload.mentionsAll()));
            }
        }
    }

    private int clampLimit(Integer limit) {
        if (limit == null || limit <= 0) return defaultHistoryLimit;
        return Math.min(limit, maxHistoryLimit);
    }
}
