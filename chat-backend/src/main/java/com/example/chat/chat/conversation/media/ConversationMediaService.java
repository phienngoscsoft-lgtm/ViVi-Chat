package com.example.chat.chat.conversation.media;

import com.example.chat.chat.attachment.AttachmentUrlSigner;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.UrlExtractor;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import jakarta.persistence.Query;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.List;
import java.util.Locale;

/**
 * Feature 013 — Aggregator media / file / link cho panel info.
 *
 * Cả 3 endpoint chia sẻ:
 * - Verify membership (403 nếu không phải) — FR-034
 * - Loại tin recall + soft-deleted + hide-for-me theo viewer — FR-030, FR-031
 * - Cắt theo mốc tham gia khi nhóm tắt cờ đọc lịch sử — Feature 029 FR-018/SC-007
 * - Cắt theo mốc "xoá lịch sử phía tôi" / "xoá hội thoại" của viewer
 * - Pagination cursor `before = createdAt`, sort DESC — R3
 *
 * Query native vì cần partial conditions (mix với user_message_hidden cho
 * hide-for-me) — JPQL không expose subquery NOT EXISTS gọn.
 */
@Service
public class ConversationMediaService {

    static final int MAX_LIMIT = 50;
    static final int SNIPPET_MAX = 80;

    @PersistenceContext
    private EntityManager em;

    private final ConversationMemberRepository memberRepo;
    private final ConversationRepository conversationRepo;
    private final AttachmentUrlSigner urlSigner;
    private final MessageStorageLabelSource storageLabels;
    private final RoomHistoryVisibility historyVisibility;

    public ConversationMediaService(ConversationMemberRepository memberRepo,
                                    ConversationRepository conversationRepo,
                                    AttachmentUrlSigner urlSigner,
                                    MessageStorageLabelSource storageLabels,
                                    RoomHistoryVisibility historyVisibility) {
        this.memberRepo = memberRepo;
        this.conversationRepo = conversationRepo;
        this.urlSigner = urlSigner;
        this.storageLabels = storageLabels;
        this.historyVisibility = historyVisibility;
    }

    public ConversationMediaDtos.PageDto<ConversationMediaDtos.MediaItemDto> listMedia(
            String viewerId, String conversationId, String type, int limit, Instant before,
            String senderId, Instant from, Instant to) {
        var resolvedId = resolveConversationId(viewerId, conversationId);
        if (resolvedId == null) {
            return new ConversationMediaDtos.PageDto<>(List.of(), null);
        }
        var viewer = requireMember(viewerId, resolvedId);
        var clampLimit = clamp(limit, 8);
        String typeFilter = switch (type == null ? "both" : type.toLowerCase(Locale.ROOT)) {
            case "image" -> "m.content_type = 'image' AND coalesce(m.metadata->>'attachment_mime', '') != 'image/gif' AND coalesce(m.metadata->>'attachment_name', '') NOT ILIKE '%.gif' AND coalesce(m.metadata->>'attachment_url', '') NOT ILIKE '%.gif'";
            case "video" -> "m.content_type = 'video'";
            case "both" -> "m.content_type IN ('image','video') AND coalesce(m.metadata->>'attachment_mime', '') != 'image/gif' AND coalesce(m.metadata->>'attachment_name', '') NOT ILIKE '%.gif' AND coalesce(m.metadata->>'attachment_url', '') NOT ILIKE '%.gif'";
            default -> throw ApiException.badRequest(
                    "INVALID_TYPE", "type phải là image | video | both");
        };
        var rows = fetchRows(viewer, typeFilter, before, clampLimit, senderId, from, to);
        var items = labelStorage(rows.stream().map(this::toMediaDto).toList(),
                ConversationMediaDtos.MediaItemDto::messageId,
                ConversationMediaDtos.MediaItemDto::withStorage);
        return paged(items, clampLimit, m -> m.createdAt());
    }

    public ConversationMediaDtos.PageDto<ConversationMediaDtos.FileItemDto> listFiles(
            String viewerId, String conversationId, int limit, Instant before,
            String senderId, Instant from, Instant to, String fileType) {
        var resolvedId = resolveConversationId(viewerId, conversationId);
        if (resolvedId == null) {
            return new ConversationMediaDtos.PageDto<>(List.of(), null);
        }
        var viewer = requireMember(viewerId, resolvedId);
        var clampLimit = clamp(limit, 5);
        // Lọc loại tệp phải nằm trong câu truy vấn, không lọc sau khi lấy trang:
        // lọc ở tầng trên chỉ thấy những gì trang hiện tại có, nên trang đầu dễ
        // rỗng dù kho vẫn còn tệp đúng loại ở phía sau.
        var fileTypeFilter = ConversationFileType.parse(fileType);
        var rows = fetchRows(viewer,
                "m.content_type = 'file'" + fileTypeFilter.sqlFragment(),
                before, clampLimit, senderId, from, to);
        var items = labelStorage(rows.stream().map(this::toFileDto).toList(),
                ConversationMediaDtos.FileItemDto::messageId,
                ConversationMediaDtos.FileItemDto::withStorage);
        return paged(items, clampLimit, f -> f.createdAt());
    }

    public ConversationMediaDtos.PageDto<ConversationMediaDtos.LinkItemDto> listLinks(
            String viewerId, String conversationId, int limit, Instant before,
            String senderId, Instant from, Instant to) {
        var resolvedId = resolveConversationId(viewerId, conversationId);
        if (resolvedId == null) {
            return new ConversationMediaDtos.PageDto<>(List.of(), null);
        }
        var viewer = requireMember(viewerId, resolvedId);
        var clampLimit = clamp(limit, 5);
        var rows = fetchRows(viewer, "m.has_url = TRUE", before, clampLimit, senderId, from, to);
        var items = rows.stream().map(ConversationMediaService::toLinkDto).toList();
        return paged(items, clampLimit, l -> l.createdAt());
    }

    public ConversationMediaDtos.PageDto<ConversationMediaDtos.VoiceItemDto> listVoices(
            String viewerId, String conversationId, int limit, Instant before,
            String senderId, Instant from, Instant to) {
        var resolvedId = resolveConversationId(viewerId, conversationId);
        if (resolvedId == null) {
            return new ConversationMediaDtos.PageDto<>(List.of(), null);
        }
        var viewer = requireMember(viewerId, resolvedId);
        var clampLimit = clamp(limit, 10);
        var rows = fetchRows(viewer, "m.content_type = 'audio'", before, clampLimit, senderId, from, to);
        var items = labelStorage(rows.stream().map(this::toVoiceDto).toList(),
                ConversationMediaDtos.VoiceItemDto::messageId,
                ConversationMediaDtos.VoiceItemDto::withStorage);
        return paged(items, clampLimit, v -> v.createdAt());
    }

    /**
     * Feature 030 (FR-016) — Tin văn bản thuần cho tab "Văn bản".
     *
     * <p>Loại trừ tin có URL: tab "Liên kết" đã liệt kê chúng kèm tiêu đề và
     * mô tả trang, hiện lại ở đây chỉ làm người dùng phải lọc bằng mắt hai lần.
     */
    public ConversationMediaDtos.PageDto<ConversationMediaDtos.TextItemDto> listTexts(
            String viewerId, String conversationId, int limit, Instant before,
            String senderId, Instant from, Instant to) {
        var resolvedId = resolveConversationId(viewerId, conversationId);
        if (resolvedId == null) {
            return new ConversationMediaDtos.PageDto<>(List.of(), null);
        }
        var viewer = requireMember(viewerId, resolvedId);
        var clampLimit = clamp(limit, 20);
        var rows = fetchRows(viewer,
                "m.content_type = 'text' and coalesce(m.has_url, false) = false",
                before, clampLimit, senderId, from, to);
        var items = rows.stream().map(this::toTextDto).toList();
        return paged(items, clampLimit, ConversationMediaDtos.TextItemDto::createdAt);
    }

    private ConversationMemberEntity requireMember(String viewerId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, viewerId);
        return memberRepo.findById(key).orElseThrow(() -> ApiException.forbidden(
                "FORBIDDEN", "Not a member of this conversation"));
    }

    /**
     * Client có thể gửi dm-key tổng hợp ("&lt;userA&gt;_&lt;userB&gt;") thay cho id
     * conversation thật, vì endpoint info trả dm-key khi cặp chưa từng chat
     * (mở hội thoại từ danh thiếp / tìm kiếm user). Map dm-key về conversation
     * thật nếu đã tồn tại; trả null khi chưa có → caller trả page rỗng thay vì
     * 403. Id không phải dm-key của viewer thì giữ nguyên để requireMember xử.
     */
    private String resolveConversationId(String viewerId, String conversationId) {
        var peerId = ChannelNames.peerFromDmKey(conversationId, viewerId);
        if (peerId == null) {
            return conversationId;
        }
        return conversationRepo.findByDmKey(ChannelNames.dmKey(viewerId, peerId))
                .map(ConversationEntity::getId)
                .orElse(null);
    }

    private static int clamp(int limit, int defaultIfBad) {
        if (limit <= 0) return defaultIfBad;
        return Math.min(limit, MAX_LIMIT);
    }

    /**
     * Query native trả +1 row (limit+1) để biết có còn page sau hay không.
     * Filter ngoài hardcoded từ caller (chỉ truyền hằng) → không nhận user input.
     *
     * <p>Mọi tab của kho (ảnh, tệp, liên kết, ghi âm, văn bản) đều đi qua đây, nên
     * mốc hiển thị chỉ cần áp một lần. Mốc gồm cả mốc tham gia (029 FR-018 — thiếu
     * thì thành viên mới xem được ảnh/tệp của phần lịch sử bị che kèm link tải đã
     * ký) lẫn mốc "xoá lịch sử phía tôi" (thiếu thì kho vẫn trưng nội dung vừa xoá).
     */
    @SuppressWarnings("unchecked")
    private List<MessageEntity> fetchRows(
            ConversationMemberEntity viewer, String filterFragment,
            Instant before, int limit, String senderId, Instant from, Instant to) {
        Instant visibleFrom = historyVisibility.visibleFromIncludingClearedHistory(viewer);
        var sql = """
                SELECT m.* FROM messages m
                WHERE m.conversation_id = :cid
                  AND m.recalled_at IS NULL
                  AND m.deleted_at IS NULL
                  AND %s
                """
                + (visibleFrom == null ? "" : "  AND m.created_at > :visibleFrom\n")
                + (senderId == null || senderId.isBlank() ? "" : "  AND m.sender_id = :senderId\n")
                + (from == null ? "" : "  AND m.created_at >= :from\n")
                + (to == null ? "" : "  AND m.created_at < :to\n")
                + (before == null ? "" : "  AND m.created_at < :before\n") + """
                  AND NOT EXISTS (
                      SELECT 1 FROM user_message_hidden h
                      WHERE h.user_id = :viewerId AND h.message_id = m.id
                  )
                ORDER BY m.created_at DESC
                LIMIT :lim
                """;
        // Thay chuỗi thay vì String.formatted: đoạn lọc loại tệp chứa ký tự '%'
        // của LIKE, mà formatted lại đọc '%' là chỉ thị định dạng và ném lỗi.
        Query q = em.createNativeQuery(sql.replace("%s", filterFragment), MessageEntity.class)
                .setParameter("cid", viewer.getConversationId())
                .setParameter("viewerId", viewer.getUserId())
                .setParameter("lim", limit + 1);
        if (visibleFrom != null) q.setParameter("visibleFrom", visibleFrom);
        if (senderId != null && !senderId.isBlank()) q.setParameter("senderId", senderId);
        if (from != null) q.setParameter("from", from);
        if (to != null) q.setParameter("to", to);
        if (before != null) q.setParameter("before", before);
        return q.getResultList();
    }

    /**
     * Feature 031 (FR-012) — Gắn nhãn diện lưu trữ cho mục thuộc kho cá nhân.
     * Hội thoại thường không có nhãn nào nên danh sách đi qua đây nguyên vẹn.
     */
    private <T> List<T> labelStorage(List<T> items,
                                     MessageIdAccessor<T> getMessageId,
                                     StorageLabelApplier<T> applyLabel) {
        if (items.isEmpty()) {
            return items;
        }
        var labels = storageLabels.labelsFor(items.stream().map(getMessageId::get).toList());
        if (labels.isEmpty()) {
            return items;
        }
        return items.stream().map(item -> {
            var label = labels.get(getMessageId.get(item));
            return label == null ? item : applyLabel.apply(item, label.storageClass(), label.expiresAt());
        }).toList();
    }

    @FunctionalInterface
    private interface MessageIdAccessor<T> {
        String get(T item);
    }

    @FunctionalInterface
    private interface StorageLabelApplier<T> {
        T apply(T item, String storageClass, Long expiresAt);
    }

    private static <T> ConversationMediaDtos.PageDto<T> paged(
            List<T> rawItems, int limit, CreatedAtAccessor<T> getCreatedAt) {
        boolean hasMore = rawItems.size() > limit;
        var items = hasMore ? rawItems.subList(0, limit) : rawItems;
        Instant nextBefore = hasMore && !items.isEmpty()
                ? getCreatedAt.get(items.get(items.size() - 1))
                : null;
        return new ConversationMediaDtos.PageDto<>(items, nextBefore);
    }

    @FunctionalInterface
    private interface CreatedAtAccessor<T> {
        Instant get(T t);
    }

    // ─── Mapping entity → DTO ──────────────────────────────────────────

    /**
     * Feature 016 — Attachment lưu {@code objectKey}; URL tải phải ký presigned
     * on-demand (giống {@link com.example.chat.chat.message.AttachmentPayloadBuilder}).
     * Fallback {@code attachmentUrl} cho tin legacy chưa backfill. Đọc thẳng
     * {@code m.getAttachmentUrl()} sẽ trả null → client crash khi parse.
     */
    private String resolveAttachmentUrl(MessageEntity m) {
        String objectKey = m.getAttachmentObjectKey();
        if (objectKey != null) {
            return urlSigner.sign(objectKey).url();
        }
        return m.getAttachmentUrl();
    }

    private ConversationMediaDtos.MediaItemDto toMediaDto(MessageEntity m) {
        return new ConversationMediaDtos.MediaItemDto(
                m.getId(),
                m.getSenderId(),
                m.getContentType(),
                resolveAttachmentUrl(m),
                m.getAttachmentMime(),
                m.getAttachmentWidth(),
                m.getAttachmentHeight(),
                m.getAttachmentDurationMs(),
                m.getCreatedAt(),
                null,
                null
        );
    }

    private ConversationMediaDtos.FileItemDto toFileDto(MessageEntity m) {
        return new ConversationMediaDtos.FileItemDto(
                m.getId(),
                m.getSenderId(),
                m.getAttachmentName(),
                resolveAttachmentUrl(m),
                m.getAttachmentMime(),
                m.getAttachmentSize(),
                m.getCreatedAt(),
                null,
                null
        );
    }

    private static ConversationMediaDtos.LinkItemDto toLinkDto(MessageEntity m) {
        String url = m.getFirstUrl();
        String domain = UrlExtractor.domainOf(url);
        String snippet = m.getText() == null ? null
                : (m.getText().length() <= SNIPPET_MAX
                        ? m.getText()
                        : m.getText().substring(0, SNIPPET_MAX));
        return new ConversationMediaDtos.LinkItemDto(
                m.getId(),
                m.getSenderId(),
                url,
                domain,
                snippet,
                m.getCreatedAt()
        );
    }

    private ConversationMediaDtos.TextItemDto toTextDto(MessageEntity m) {
        return new ConversationMediaDtos.TextItemDto(
                m.getId(),
                m.getSenderId(),
                m.getText(),
                m.getCreatedAt()
        );
    }

    private ConversationMediaDtos.VoiceItemDto toVoiceDto(MessageEntity m) {
        return new ConversationMediaDtos.VoiceItemDto(
                m.getId(),
                m.getSenderId(),
                resolveAttachmentUrl(m),
                m.getAttachmentMime(),
                m.getAttachmentDurationMs(),
                m.getCreatedAt(),
                null,
                null
        );
    }
}
