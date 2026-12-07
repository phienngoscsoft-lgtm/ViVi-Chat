package com.example.chat.chat.bookmark;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.sticker.StickerService;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.config.AppProperties;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import com.example.chat.avatar.AvatarProperties;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Bookmark cá nhân ("Tin nhắn quan trọng" — Zalo).
 *
 * Cá nhân — peer không thấy (FR-030). Limit 1000/user (FR-032). Bookmark tin
 * đã recall vẫn giữ entry với placeholder (FR-033). Cascade xoá khi user
 * delete-for-me cùng tin được xử lý ở {@code HiddenMessageService} (FR-034).
 */
@Service
public class BookmarkService {

    private final MessageRepository messageRepo;
    private final MessageBookmarkRepository bookmarkRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final StickerService stickerService;
    private final AppProperties props;
    private final AvatarProperties avatarProps;

    private static final int DEFAULT_LIMIT = 30;
    private static final int MAX_LIMIT = 100;

    private final com.example.chat.chat.message.AttachmentPayloadBuilder attachmentPayloadBuilder;
    private final com.example.chat.chat.message.MentionUtils mentionUtils;
    private final RoomHistoryVisibility historyVisibility;

    public BookmarkService(MessageRepository messageRepo,
                           MessageBookmarkRepository bookmarkRepo,
                           ConversationRepository conversationRepo,
                           ConversationMemberRepository memberRepo,
                           UserRepository userRepo,
                           StickerService stickerService,
                           AppProperties props,
                           AvatarProperties avatarProps,
                           com.example.chat.chat.message.AttachmentPayloadBuilder attachmentPayloadBuilder,
                           com.example.chat.chat.message.MentionUtils mentionUtils,
                           RoomHistoryVisibility historyVisibility) {
        this.messageRepo = messageRepo;
        this.bookmarkRepo = bookmarkRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.stickerService = stickerService;
        this.props = props;
        this.avatarProps = avatarProps;
        this.attachmentPayloadBuilder = attachmentPayloadBuilder;
        this.mentionUtils = mentionUtils;
        this.historyVisibility = historyVisibility;
    }

    @Transactional
    public BookmarkDtos.BookmarkState setBookmark(String callerId, String messageId, boolean bookmarked) {
        MessageEntity msg = messageRepo.jdbcFindById(messageId)
                .orElseThrow(() -> ApiException.notFound("Message not found"));
        ensureMember(msg.getConversationId(), callerId);

        var key = new MessageBookmarkEntity.Key(callerId, messageId);
        var existing = bookmarkRepo.findById(key).orElse(null);

        if (bookmarked) {
            ensureVisibleUnderJoinCutoff(msg, callerId);
            if (existing != null) {
                // Idempotent — trả về bookmarkedAt ban đầu, không INSERT mới.
                return new BookmarkDtos.BookmarkState(
                        messageId, true, existing.getBookmarkedAt().toEpochMilli());
            }
            // Check limit trước khi INSERT (FR-032). Đếm theo bookmark ĐANG HIỆN:
            // bookmark của tin đã ẩn không nằm trong danh sách nên cũng không nên
            // chiếm quota của người dùng.
            int limit = props.messageActions().bookmark().maxPerUser();
            if (bookmarkRepo.countVisibleForUser(callerId) >= limit) {
                throw ApiException.conflict("BOOKMARK_LIMIT_REACHED",
                        "Đã đạt giới hạn " + limit + " tin nhắn quan trọng — vui lòng bỏ bớt");
            }
            Instant now = Instant.now();
            bookmarkRepo.save(new MessageBookmarkEntity(callerId, messageId, now));
            return new BookmarkDtos.BookmarkState(messageId, true, now.toEpochMilli());
        }

        // Unset
        if (existing != null) bookmarkRepo.deleteById(key);
        return new BookmarkDtos.BookmarkState(messageId, false, null);
    }

    @Transactional
    public BookmarkDtos.BookmarkListResponse list(String callerId, Integer limit, Long before) {
        int pageSize = clampLimit(limit);
        var pageReq = PageRequest.of(0, pageSize + 1);

        var rows = before == null
                ? bookmarkRepo.findPage(callerId, pageReq)
                : bookmarkRepo.findPageBefore(callerId, Instant.ofEpochMilli(before), pageReq);

        boolean hasMore = rows.size() > pageSize;
        var page = hasMore ? rows.subList(0, pageSize) : rows;
        if (page.isEmpty()) {
            return new BookmarkDtos.BookmarkListResponse(List.of(), null, false);
        }

        // Batch load messages + conversations + peer user info.
        var msgIds = page.stream().map(MessageBookmarkEntity::getMessageId).toList();
        var messages = messageRepo.jdbcFindAllById(msgIds);
        Map<String, MessageEntity> msgById = new HashMap<>();
        for (var m : messages) msgById.put(m.getId(), m);

        var convIds = messages.stream().map(MessageEntity::getConversationId).distinct().toList();
        Map<String, ConversationEntity> convById = new HashMap<>();
        for (var c : conversationRepo.findAllById(convIds)) convById.put(c.getId(), c);

        // Batch load senders of bookmarked messages
        var senderIds = messages.stream().map(MessageEntity::getSenderId).distinct().toList();
        var senders = userRepo.findAllById(senderIds);
        Map<String, BookmarkDtos.PeerInfo> senderById = new HashMap<>();
        for (var u : senders) {
            senderById.put(u.id(), new BookmarkDtos.PeerInfo(u.id(), u.username(), u.displayName(),
                    com.example.chat.avatar.AvatarDto.ofNullable(
                            com.example.chat.avatar.AvatarTrashEntity.SCOPE_USER,
                            u.avatarBaseKey(),
                            u.avatarMime(),
                            avatarProps.publicBaseUrl()
                    )));
        }

        // Map conversationId → peer (member khác caller). Dùng 1 query/conv (đơn giản).
        Map<String, BookmarkDtos.PeerInfo> peerByConvId = new HashMap<>();
        for (var c : convById.values()) {
            if (c.isRoom()) {
                peerByConvId.put(c.getId(),
                        new BookmarkDtos.PeerInfo(
                                c.getId(),
                                "",
                                c.getName(),
                                com.example.chat.avatar.AvatarDto.ofNullable(
                                        com.example.chat.avatar.AvatarTrashEntity.SCOPE_ROOM,
                                        c.getAvatarBaseKey(),
                                        c.getAvatarMime(),
                                        avatarProps.publicBaseUrl()
                                )));
            } else {
                var peerOpt = memberRepo.findByConversationId(c.getId()).stream()
                        .filter(mem -> !mem.getUserId().equals(callerId))
                        .findFirst();
                if (peerOpt.isEmpty()) continue;
                String peerId = peerOpt.get().getUserId();
                Optional<User> peerUser = userRepo.findById(peerId);
                if (peerUser.isEmpty()) continue;
                var u = peerUser.get();
                peerByConvId.put(c.getId(),
                        new BookmarkDtos.PeerInfo(u.id(), u.username(), u.displayName(),
                                com.example.chat.avatar.AvatarDto.ofNullable(
                                        com.example.chat.avatar.AvatarTrashEntity.SCOPE_USER,
                                        u.avatarBaseKey(),
                                        u.avatarMime(),
                                        avatarProps.publicBaseUrl()
                                )));
            }
        }

        // Tin đã biến mất (purge / drop partition cũ) ⇒ bookmark thành rác: không
        // mở được mà vẫn ăn hạn mức 1000. V27 đã bỏ FK message_bookmarks→messages
        // nên không còn ON DELETE CASCADE dọn hộ — dọn ngay tại lượt đọc này.
        var orphanIds = page.stream()
                .map(MessageBookmarkEntity::getMessageId)
                .filter(id -> !msgById.containsKey(id))
                .toList();
        if (!orphanIds.isEmpty()) {
            bookmarkRepo.deleteAllByUserIdAndMessageIdIn(callerId, orphanIds);
        }

        var items = new ArrayList<BookmarkDtos.BookmarkEntryDto>(page.size());
        for (var b : page) {
            MessageEntity m = msgById.get(b.getMessageId());
            if (m == null) continue; // vừa dọn ở trên
            ConversationEntity conv = convById.get(m.getConversationId());
            BookmarkDtos.PeerInfo peer = peerByConvId.get(m.getConversationId());
            if (peer == null) continue;

            BookmarkDtos.PeerInfo sender = senderById.get(m.getSenderId());
            if (sender == null) {
                sender = new BookmarkDtos.PeerInfo(m.getSenderId(), "", "Người dùng " + m.getSenderId(), null);
            }

            String counterparty = m.getSenderId().equals(callerId) ? peer.id() : callerId;
            var payload = DmDtos.MessagePayload.of(
                    m.getId(), m.getSenderId(), counterparty,
                    // Lượt nhắc lưu dạng `<@userId>` — dịch để danh sách tin đã lưu
                    // hiện tên người, không phải id thô.
                    m.getContentType(), mentionUtils.resolveMentions(m.getText()),
                    m.getCreatedAt().toEpochMilli(), m.getClientMessageId(),
                    List.of(),
                    m.isRecalled(), m.isForwarded(), true, null,
                    // Feature 016 — link tải ký tươi qua builder chung (FR-013).
                    attachmentPayloadBuilder.refOf(m),
                    // Feature 011 — Bookmark list cần render sticker preview để
                    // user nhận ra tin đã bookmark; lookup qua service (null
                    // nếu sticker đã hard-delete → FE fallback).
                    stickerService.refOrNullById(m.getStickerId()),
                    // Feature 012 — Build ContactRef inline (snapshot 4 cột).
                    m.getContactUserId() == null ? null : new DmDtos.ContactRef(
                            m.getContactUserId(), m.getContactUsername(),
                            m.getContactDisplayName(), m.getContactAvatarUrl()),
                    // Feature 017 — Link preview snapshot.
                    DmDtos.linkPreviewRefOf(
                            m.getFirstUrl(), m.getLinkTitle(),
                            m.getLinkDescription(), m.getLinkImageUrl(),
                            m.getLinkSiteName()));
            items.add(new BookmarkDtos.BookmarkEntryDto(
                    payload,
                    new BookmarkDtos.OriginDmInfo(conv.getId(), peer),
                    b.getBookmarkedAt().toEpochMilli(),
                    sender));
        }

        Long nextBefore = hasMore
                ? page.get(page.size() - 1).getBookmarkedAt().toEpochMilli()
                : null;
        return new BookmarkDtos.BookmarkListResponse(items, nextBefore, hasMore);
    }

    private void ensureMember(String conversationId, String userId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (memberRepo.findById(key).isEmpty()) {
            throw ApiException.notFound("Message not found");
        }
    }

    /**
     * Tin trước mốc tham gia (nhóm tắt "cho thành viên mới xem lịch sử" — 029) thì
     * coi như không tồn tại. Thiếu bước này, thành viên mới lấy id tin cũ từ
     * {@code replyToMessageId} của một tin trả lời, bookmark nó rồi đọc toàn văn
     * kèm tệp trong "Tin nhắn quan trọng" (SEC-21). Chỉ chặn lúc thêm: danh sách
     * chỉ gồm những gì đã thêm được, và bỏ bookmark thì luôn phải làm được.
     */
    private void ensureVisibleUnderJoinCutoff(MessageEntity msg, String callerId) {
        Instant visibleFrom = historyVisibility.visibleFrom(callerId, msg.getConversationId());
        if (visibleFrom != null && !msg.getCreatedAt().isAfter(visibleFrom)) {
            throw ApiException.notFound("Message not found");
        }
    }

    private static int clampLimit(Integer limit) {
        if (limit == null || limit <= 0) return DEFAULT_LIMIT;
        return Math.min(limit, MAX_LIMIT);
    }
}
