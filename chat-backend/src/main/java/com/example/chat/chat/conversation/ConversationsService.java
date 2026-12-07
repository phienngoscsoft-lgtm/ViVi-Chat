package com.example.chat.chat.conversation;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.config.AppProperties;
import com.example.chat.user.UserSummary;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.Map;

@Service
public class ConversationsService {

    private final ConversationSummaryRepository repo;
    private final ConversationMemberRepository memberRepo;
    private final MessageRepository messageRepo;
    private final AvatarProperties avatarProps;
    private final ConversationRepository conversationRepo;
    private final OutboxService outboxService;
    private final AppProperties appProps;
    private final com.example.chat.chat.message.MentionUtils mentionUtils;
    private final UserNicknameRepository nicknameRepo;

    /** Dấu hiệu văn bản có tham chiếu người dùng — xem {@code MentionUtils}. */
    private static final String MENTION_MARKER = "<@";

    public ConversationsService(ConversationSummaryRepository repo,
                                ConversationMemberRepository memberRepo,
                                MessageRepository messageRepo,
                                AvatarProperties avatarProps,
                                ConversationRepository conversationRepo,
                                OutboxService outboxService,
                                AppProperties appProps,
                                com.example.chat.chat.message.MentionUtils mentionUtils,
                                UserNicknameRepository nicknameRepo) {
        this.repo = repo;
        this.memberRepo = memberRepo;
        this.messageRepo = messageRepo;
        this.avatarProps = avatarProps;
        this.conversationRepo = conversationRepo;
        this.outboxService = outboxService;
        this.appProps = appProps;
        this.mentionUtils = mentionUtils;
        this.nicknameRepo = nicknameRepo;
    }

    /**
     * Tên gợi nhớ người xem đang đặt cho người khác, nạp một lần cho cả danh
     * sách. Dòng xem trước phải hiện đúng cái tên người xem tự đặt, nên không
     * dùng được bản dịch bằng tên hiển thị toàn cục.
     */
    private Map<String, String> preferredNamesOf(String viewerId) {
        var result = new java.util.HashMap<String, String>();
        for (var nickname : nicknameRepo.findByIdUserId(viewerId)) {
            result.put(nickname.getTargetId(), nickname.getNickname());
        }
        return result;
    }

    public ConversationsDtos.ConversationsListResponse list(String viewerId) {
        // Feature 014 — Merge 2 list (DM + ROOM) → sort theo (pinned desc nulls
        // last, lastMessageTs desc). 2 query đơn giản hơn UNION ALL phức tạp
        // do peer info chỉ áp dụng cho DM.
        var dms = repo.listForUser(viewerId);
        var roomsAndSelf = repo.listRoomsAndSelfForUser(viewerId);
        var merged = new ArrayList<ConversationsDtos.ConversationSummary>(
                dms.size() + roomsAndSelf.size());
        for (var row : dms) merged.add(toDmSummary(row, viewerId));
        for (var row : roomsAndSelf) {
            merged.add(ConversationEntity.TYPE_SELF.equals(row.getType())
                    ? toSelfSummary(row, viewerId)
                    : toRoomSummary(row, viewerId));
        }

        merged.sort(Comparator
                // Pinned trên cùng (true trước false)
                .comparing((ConversationsDtos.ConversationSummary s) -> !s.isPinned())
                // Sau đó theo timestamp tin nhắn cuối DESC
                .thenComparing((a, b) -> {
                    long ta = a.lastMessage() == null ? 0L : a.lastMessage().ts();
                    long tb = b.lastMessage() == null ? 0L : b.lastMessage().ts();
                    return Long.compare(tb, ta);
                }));

        return new ConversationsDtos.ConversationsListResponse(merged);
    }

    private ConversationsDtos.ConversationSummary toDmSummary(
            ConversationSummaryRow row, String viewerId) {
        var lastMessage = buildLastMessage(row, viewerId);
        // DM: avatar = avatar của peer (Feature 015 FR-009).
        var avatar = AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER,
                row.getAvatarBaseKey(), row.getAvatarMime(),
                avatarProps.publicBaseUrl());
        // Gắn cùng avatar đó vào `peer`: nhiều màn (thêm thành viên vào nhóm,
        // lọc người gửi, chuyển tiếp) chỉ cầm `peer` chứ không cầm cả hội thoại,
        // thiếu ở đây là chúng rơi về chữ cái đầu dù người kia đã có ảnh.
        var peer = new UserSummary(
                row.getPeerId(),
                row.getPeerUsername(),
                row.getPeerDisplayName(),
                avatar);
        return new ConversationsDtos.ConversationSummary(
                row.getConversationId(),
                "dm",
                peer,
                null,
                avatar,
                null, null,
                lastMessage,
                row.getPinnedAt() != null,
                row.getMutedUntil(),
                row.getUnreadCount(),
                row.getAssignedTagId(),
                Boolean.TRUE.equals(row.getIsMovedToKhac()));
    }

    /**
     * Feature 030 — Summary của kho cá nhân "My Documents".
     *
     * <p>Không có `peer` (không đối phương), không có `name` và không có avatar:
     * nhãn lẫn biểu tượng của kho do client quyết định, lưu xuống DB chỉ tạo dữ
     * liệu chết khi đổi nhãn. `unreadCount` set cứng 0 (INV-03) — query đã tự
     * ra 0 nhưng viết tường minh ở đây để bất biến không phụ thuộc vào một chi
     * tiết của câu SQL ở nơi khác.
     */
    private ConversationsDtos.ConversationSummary toSelfSummary(
            ConversationSummaryRow row, String viewerId) {
        return new ConversationsDtos.ConversationSummary(
                row.getConversationId(),
                ConversationEntity.TYPE_SELF,
                null,
                null,
                null,
                null,
                null,
                buildLastMessage(row, viewerId),
                row.getPinnedAt() != null,
                row.getMutedUntil(),
                0,
                row.getAssignedTagId(),
                Boolean.TRUE.equals(row.getIsMovedToKhac()));
    }

    private ConversationsDtos.ConversationSummary toRoomSummary(
            ConversationSummaryRow row, String viewerId) {
        var lastMessage = buildLastMessage(row, viewerId);
        // FR-020: nếu sender là viewer, FE hiển thị "Bạn: ..." → server không
        // cần lastMessageSenderDisplayName. Trả null cho case đó.
        String senderName = viewerId.equals(row.getLastMessageSenderId())
                ? null
                : row.getLastMessageSenderDisplayName();
        var avatar = AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_ROOM,
                row.getAvatarBaseKey(), row.getAvatarMime(),
                avatarProps.publicBaseUrl());
        return new ConversationsDtos.ConversationSummary(
                row.getConversationId(),
                "room",
                null,
                row.getName(),
                avatar,
                row.getMemberCount(),
                senderName,
                lastMessage,
                row.getPinnedAt() != null,
                row.getMutedUntil(),
                row.getUnreadCount(),
                row.getAssignedTagId(),
                Boolean.TRUE.equals(row.getIsMovedToKhac()));
    }

    private ConversationsDtos.LastMessagePreview buildLastMessage(
            ConversationSummaryRow row, String viewerId) {
        if (row.getLastMessageId() == null) {
            return null;
        }
        String contentType = row.getLastMessageContentType() == null
                ? "text" : row.getLastMessageContentType();
        return new ConversationsDtos.LastMessagePreview(
                row.getLastMessageId(),
                resolvePreviewText(row.getLastMessageText(), contentType, viewerId),
                contentType,
                row.getLastMessageTs() == null ? 0L : row.getLastMessageTs(),
                viewerId.equals(row.getLastMessageSenderId()),
                row.getLastMessageRecalledAt() != null);
    }

    /**
     * Tin hệ thống gọi tên người trong câu ("Alice đã thêm Dave") nên tham chiếu
     * dịch ra tên trần; tin thường thì đó là lượt nhắc, giữ dấu {@code @}.
     */
    private String resolvePreviewText(String text, String contentType, String viewerId) {
        if (text == null) return "";
        // Tuyệt đại đa số tin không nhắc ai — thoát sớm để danh sách hội thoại
        // không sinh một truy vấn tên gợi nhớ cho mỗi dòng.
        if (!text.contains(MENTION_MARKER)) return text;
        return com.example.chat.chat.message.MessageContentType.SYSTEM.equals(contentType)
                ? mentionUtils.resolveReferences(text)
                : mentionUtils.resolveMentions(text, preferredNamesOf(viewerId));
    }

    @Transactional
    public void markAsRead(String viewerId, String conversationId, String messageId) {
        var conversation = conversationRepo.findById(conversationId)
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));

        var key = new ConversationMemberEntity.Key(conversationId, viewerId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.forbidden("FORBIDDEN", "Bạn không phải thành viên của hội thoại này");
        }

        // Read-receipt fan-out chỉ bật cho DM và nhóm nhỏ. Nhóm lớn VẪN cập nhật
        // mốc đọc của riêng người gọi (để unreadCount reset đúng và không hiện
        // lại khi reload) nhưng KHÔNG phát receipt cho các thành viên khác —
        // tránh fan-out tốn kém.
        boolean broadcastReceipt = true;
        if (conversation.isRoom()) {
            int memberCount = memberRepo.findByConversationId(conversationId).size();
            broadcastReceipt = memberCount <= appProps.readReceipts().maxGroupMembers();
        }

        MessageEntity messageToMark;
        if (messageId != null && !messageId.isBlank()) {
            messageToMark = messageRepo.jdbcFindById(messageId)
                    .orElseThrow(() -> ApiException.notFound("Message not found"));
            if (!messageToMark.getConversationId().equals(conversationId)) {
                throw ApiException.badRequest("INVALID_MESSAGE", "Tin nhắn không thuộc hội thoại này");
            }
        } else {
            var latestMessageIdOpt = messageRepo.findLatestMessageId(conversationId);
            if (latestMessageIdOpt.isPresent()) {
                messageToMark = messageRepo.jdbcFindById(latestMessageIdOpt.get()).orElse(null);
                if (messageToMark == null) return;
            } else {
                return;
            }
        }

        // DB-01 — so sánh thẳng trên last_read_at đã denormalize, không tra
        // messages theo id nữa. Chỉ tiến mốc đọc, không lùi — phép so nằm trong
        // câu UPDATE để hai lượt đánh dấu đồng thời không làm lùi mốc.
        boolean advanced = memberRepo.advanceLastRead(
                conversationId, viewerId, messageToMark.getId(), messageToMark.getCreatedAt()) == 1;

        if (advanced && broadcastReceipt) {
            String finalChannel = conversation.isRoom()
                    ? ChannelNames.room(conversationId)
                    : "chat:dm:" + conversation.getDmKey();

            var eventPayload = Map.of(
                    "type", "message.read",
                    "conversationId", conversationId,
                    "userId", viewerId,
                    "lastReadMessageId", messageToMark.getId(),
                    "lastReadMessageTs", messageToMark.getCreatedAt().toEpochMilli()
            );

            // RT-01 — Realtime read-receipt qua outbox (at-least-once, bắn sau
            // AFTER_COMMIT, không giữ I/O trong transaction). Silent push đồng bộ
            // trạng thái đã-đọc sang thiết bị khác của viewer được OutboxService
            // phát sinh từ event "message.read".
            outboxService.saveEvent(finalChannel, eventPayload);
        }
    }

    @Transactional
    public void markAllAsRead(String viewerId) {
        memberRepo.markAllAsRead(viewerId);

        String systemChannel = ChannelNames.system(viewerId);
        var eventPayload = Map.of(
                "type", "read_all_sync",
                "userId", viewerId,
                "at", Instant.now().toEpochMilli()
        );

        // RT-01 — Realtime + silent push (xóa thông báo/reset badge trên di động)
        // đi qua outbox thay vì publish/FCM trực tiếp trong transaction.
        outboxService.saveEvent(systemChannel, eventPayload);
    }

    /**
     * Đánh dấu hội thoại là CHƯA đọc (tham chiếu Zalo "Mark as unread"): lùi mốc
     * đọc của người gọi về ngay TRƯỚC tin đến mới nhất, để hội thoại hiện lại
     * đúng 1 tin chưa đọc. Chỉ tác động tới member của người gọi; không phát
     * read-receipt cho người khác.
     *
     * <p>Không có tin đến nào (hội thoại rỗng hoặc chỉ có tin của chính người
     * gọi) → không có gì để đánh dấu chưa đọc → no-op. Nếu tin đến mới nhất là
     * tin đầu tiên của hội thoại thì mốc đọc bị xoá (null).
     */
    @Transactional
    public void markAsUnread(String viewerId, String conversationId) {
        conversationRepo.findById(conversationId)
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));

        var key = new ConversationMemberEntity.Key(conversationId, viewerId);
        var member = memberRepo.findById(key)
                .orElseThrow(() -> ApiException.forbidden(
                        "FORBIDDEN", "Bạn không phải thành viên của hội thoại này"));

        var latestInboundIdOpt = messageRepo.findLatestInboundMessageId(conversationId, viewerId);
        if (latestInboundIdOpt.isEmpty()) {
            return; // không có tin đến → không thể đánh dấu chưa đọc
        }
        var latestInbound = messageRepo.jdbcFindById(latestInboundIdOpt.get()).orElse(null);
        if (latestInbound == null) {
            return;
        }

        // Mốc đọc mới = tin ngay TRƯỚC tin đến mới nhất; null nếu nó là tin đầu
        // tiên của hội thoại → khi đó tin đến mới nhất được tính là chưa đọc.
        var prevIdOpt = messageRepo.findLatestMessageIdBefore(
                conversationId, latestInbound.getCreatedAt());
        var prev = prevIdOpt.flatMap(messageRepo::jdbcFindById).orElse(null);
        member.setLastReadMessageId(prev != null ? prev.getId() : null);
        member.setLastReadAt(prev != null ? prev.getCreatedAt() : null);
        memberRepo.save(member);
    }

    /**
     * Xóa lịch sử trò chuyện CHỈ Ở PHÍA người gọi (tham chiếu Zalo "Delete chat
     * history"): đặt mốc {@code history_cleared_at = now()} trên
     * {@code conversation_members}. Đối phương không bị ảnh hưởng, tin nhắn không
     * bị xóa vật lý; các query lịch sử chỉ trả tin created_at &gt; mốc này.
     *
     * <p>Publish {@code conversation.history_cleared} lên kênh cá nhân
     * {@code system:<viewerId>} để các thiết bị khác của chính user (web/mobile)
     * ẩn lịch sử ngay, giống {@code read_all_sync}. Idempotent — gọi lại chỉ dời
     * mốc tới hiện tại.
     */
    @Transactional
    public void clearHistory(String viewerId, String conversationId) {
        clearHistoryAndNotify(viewerId, conversationId, EVENT_HISTORY_CLEARED);
    }

    /**
     * Xóa hội thoại khỏi danh sách CHỈ Ở PHÍA người gọi (tham chiếu Zalo
     * "Delete" khi vuốt): dùng chung mốc {@code history_cleared_at} với
     * {@link #clearHistory}. Vì query danh sách yêu cầu hội thoại có ít nhất
     * một tin nhắn hiển thị được, đặt mốc = now() khiến hội thoại biến mất khỏi
     * danh sách và <b>tự quay lại</b> khi có tin mới — đúng hành vi Zalo.
     *
     * <p>Khác {@link #clearHistory} ở loại sự kiện realtime: thiết bị khác nhận
     * {@code conversation.deleted} thì gỡ hẳn item khỏi danh sách, trong khi
     * {@code conversation.history_cleared} chỉ reset preview.
     *
     * <p>Người gọi vẫn là thành viên hội thoại — không rời nhóm, không ảnh
     * hưởng người khác. Idempotent.
     */
    @Transactional
    public void deleteForViewer(String viewerId, String conversationId) {
        clearHistoryAndNotify(viewerId, conversationId, EVENT_DELETED);
    }

    /** Loại sự kiện realtime bắn lên {@code system:<viewerId>} sau khi dời mốc lịch sử. */
    private static final String EVENT_HISTORY_CLEARED = "conversation.history_cleared";
    private static final String EVENT_DELETED = "conversation.deleted";

    private void clearHistoryAndNotify(String viewerId, String conversationId, String eventType) {
        var conversation = conversationRepo.findById(conversationId)
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));

        // Feature 030 — Kho cá nhân không xoá và không ẩn được (FR-004): cả hai
        // đường đều dời mốc history_cleared_at, tức nội dung người dùng chủ ý
        // cất đi sẽ biến mất khỏi chính nơi dùng để cất. Muốn bỏ từng mục thì
        // dùng "xoá ở phía tôi" trên mục đó.
        if (conversation.isSelf()) {
            throw ApiException.badRequest("STORE_NOT_DELETABLE",
                    "Không thể xoá hoặc ẩn My Documents");
        }

        var key = new ConversationMemberEntity.Key(conversationId, viewerId);
        var member = memberRepo.findById(key)
                .orElseThrow(() -> ApiException.forbidden(
                        "FORBIDDEN", "Bạn không phải thành viên của hội thoại này"));

        Instant clearedAt = Instant.now();
        member.setHistoryClearedAt(clearedAt);
        memberRepo.save(member);

        String systemChannel = ChannelNames.system(viewerId);
        var eventPayload = Map.of(
                "type", eventType,
                "conversationId", conversationId,
                "at", clearedAt.toEpochMilli()
        );

        // RT-01 — Đi qua outbox (bắn sau AFTER_COMMIT). Sự kiện này không kèm push.
        outboxService.saveEvent(systemChannel, eventPayload);
    }

    public java.util.Map<String, Integer> getUnreadSync(String viewerId) {
        var dms = repo.listForUser(viewerId);
        var roomsAndSelf = repo.listRoomsAndSelfForUser(viewerId);
        var map = new java.util.HashMap<String, Integer>();
        for (var row : dms) {
            map.put(row.getConversationId(), row.getUnreadCount());
        }
        for (var row : roomsAndSelf) {
            map.put(row.getConversationId(), row.getUnreadCount());
        }
        return map;
    }
}

