package com.example.chat.chat.mydocuments;

import com.example.chat.chat.attachment.AttachmentReferenceCleaner;
import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.attachment.AttachmentUrlSigner;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessagePurgeService;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Base64;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Feature 031 — Màn dọn dẹp: liệt kê, xoá hàng loạt, và giữ dài hạn.
 *
 * <p>Xoá ở đây là XOÁ THẬT, không soft-delete: kho chỉ có một thành viên, người
 * dùng vừa xác nhận, và mục đích của thao tác là lấy lại chỗ ngay. Giữ tin 30
 * ngày như đường dọn tin nhắn thường thì màn dọn dẹp không giải phóng được gì.
 */
@Service
public class MyDocumentsCleanupService {

    private static final Logger log = LoggerFactory.getLogger(MyDocumentsCleanupService.class);

    static final int DEFAULT_PAGE_SIZE = 30;
    static final int MAX_PAGE_SIZE = 50;
    static final String SORT_SIZE_DESC = "size_desc";

    private final MyDocumentsItemRepository itemRepo;
    private final MyDocumentsProvisioningService provisioningService;
    private final MyDocumentsStorageService storageService;
    private final MessageRepository messageRepo;
    private final MessagePurgeService purgeService;
    private final AttachmentRepository attachmentRepo;
    private final AttachmentReferenceCleaner attachmentCleaner;
    private final AttachmentUrlSigner urlSigner;
    private final OutboxService outboxService;

    public MyDocumentsCleanupService(MyDocumentsItemRepository itemRepo,
                                     MyDocumentsProvisioningService provisioningService,
                                     MyDocumentsStorageService storageService,
                                     MessageRepository messageRepo,
                                     MessagePurgeService purgeService,
                                     AttachmentRepository attachmentRepo,
                                     AttachmentReferenceCleaner attachmentCleaner,
                                     AttachmentUrlSigner urlSigner,
                                     OutboxService outboxService) {
        this.itemRepo = itemRepo;
        this.provisioningService = provisioningService;
        this.storageService = storageService;
        this.messageRepo = messageRepo;
        this.purgeService = purgeService;
        this.attachmentRepo = attachmentRepo;
        this.attachmentCleaner = attachmentCleaner;
        this.urlSigner = urlSigner;
        this.outboxService = outboxService;
    }

    /** FR-018, FR-019 — Một trang của màn dọn dẹp. */
    @Transactional(readOnly = true)
    public MyDocumentsDtos.CleanupItemPage list(String ownerId, String sort, String kind,
                                                String storageClass, Integer limit, String cursor) {
        provisioningService.getOrCreate(ownerId);
        int pageSize = clampLimit(limit);
        boolean bySize = !"newest".equals(sort);
        var decoded = Cursor.decode(cursor);

        // Lấy dư một dòng để biết còn trang sau hay không, thay vì đếm tổng.
        var rows = bySize
                ? itemRepo.findPageBySizeDesc(ownerId, kind, storageClass,
                        decoded == null ? null : decoded.sizeBytes(),
                        decoded == null ? null : decoded.messageId(), pageSize + 1)
                : itemRepo.findPageByNewest(ownerId, kind, storageClass,
                        decoded == null ? null : decoded.createdAt(),
                        decoded == null ? null : decoded.messageId(), pageSize + 1);

        boolean hasMore = rows.size() > pageSize;
        var page = hasMore ? rows.subList(0, pageSize) : rows;
        var items = toItems(page);
        String nextCursor = hasMore ? Cursor.encode(page.get(page.size() - 1)) : null;
        return new MyDocumentsDtos.CleanupItemPage(items, nextCursor);
    }

    /**
     * FR-022 → FR-025 — Xoá hàng loạt và giải phóng dung lượng.
     *
     * <p>Idempotent với id đã xoá: mục không còn thì bỏ qua, không lỗi — người
     * dùng bấm hai lần hoặc hai thiết bị cùng xoá là chuyện bình thường.
     */
    @Transactional
    public MyDocumentsDtos.DeleteItemsResponse deleteItems(String ownerId, List<String> messageIds) {
        var items = itemRepo.findAllByOwnerIdAndMessageIdIn(ownerId, messageIds);
        rejectForeignItems(ownerId, messageIds, items);

        long usedBefore = storageService.usedBytes(ownerId);
        var removedIds = new ArrayList<String>(items.size());
        for (MyDocumentsItemEntity item : items) {
            deleteItem(item);
            removedIds.add(item.getMessageId());
        }
        long usedAfter = storageService.usedBytes(ownerId);

        if (!removedIds.isEmpty()) {
            outboxService.saveEvent(ChannelNames.self(ownerId),
                    MyDocumentsDtos.ItemsRemovedEvent.of(removedIds,
                            MyDocumentsDtos.ItemsRemovedEvent.REASON_MANUAL,
                            usedAfter, Instant.now().toEpochMilli()));
        }
        return new MyDocumentsDtos.DeleteItemsResponse(
                removedIds.size(), usedBefore - usedAfter, usedAfter);
    }

    /**
     * FR-013 — Chuyển một mục lưu tạm sang dài hạn.
     *
     * <p>Mục đã dài hạn thì trả về trạng thái hiện tại thay vì báo lỗi: người
     * dùng bấm lại trên thiết bị thứ hai không phải là sai.
     */
    @Transactional
    public MyDocumentsDtos.KeepItemResponse keepPermanently(String ownerId, String messageId) {
        var item = itemRepo.findById(messageId)
                .orElseThrow(() -> ApiException.notFound("ITEM_NOT_FOUND",
                        "Không tìm thấy nội dung này trong kho"));
        if (!item.getOwnerId().equals(ownerId)) {
            throw ApiException.forbidden("NOT_STORE_OWNER", "Nội dung này không thuộc kho của bạn");
        }
        if (!item.isTemporary()) {
            return new MyDocumentsDtos.KeepItemResponse(messageId,
                    item.getStorageClass().name(), storageService.usedBytes(ownerId));
        }
        if (!storageService.hasRoomFor(ownerId, item.getSizeBytes())) {
            throw ApiException.conflict("QUOTA_EXCEEDED",
                    "Kho không còn đủ chỗ cho nội dung này — hãy dọn bớt rồi thử lại");
        }

        item.keepPermanently();
        itemRepo.save(item);

        long usedBytes = storageService.usedBytes(ownerId);
        outboxService.saveEvent(ChannelNames.self(ownerId),
                MyDocumentsDtos.ItemKeptEvent.of(messageId, usedBytes, Instant.now().toEpochMilli()));
        return new MyDocumentsDtos.KeepItemResponse(messageId,
                MyDocumentsItemEntity.StorageClass.PERMANENT.name(), usedBytes);
    }

    /**
     * Xoá một mục: dòng item → tin nhắn (xoá cứng, dọn cả dữ liệu con) → object
     * trên storage NẾU không còn tin nào khác tham chiếu.
     *
     * <p>Thứ tự quan trọng: hỏi {@code attachmentCleaner} TRƯỚC khi xoá tin, vì
     * phép đếm tham chiếu loại trừ chính tin đang xoá — xoá trước thì phép đếm
     * mất mốc so sánh. Và dọn storage TRƯỚC mọi thao tác xoá trong DB: storage lỗi
     * thì mục còn nguyên để job lần sau thử lại. Xoá dòng item trước thì một lần
     * storage lỗi để lại tin không còn mục nào trỏ tới, không ai dọn nữa.
     */
    void deleteItem(MyDocumentsItemEntity item) {
        var loaded = messageRepo.jdbcFindAllById(List.of(item.getMessageId()));
        var message = loaded.isEmpty() ? null : loaded.get(0);
        if (message == null) {
            // Dòng mồ côi: tin đã biến mất qua một đường khác. Vẫn phải hỏi xem
            // file còn ai dùng không, nếu không object sẽ nằm lại vĩnh viễn.
            cleanupOrphanAttachment(item);
        } else {
            attachmentCleaner.cleanupAttachmentOf(message);
            purgeService.purge(message.getId(), message.getCreatedAt());
        }
        itemRepo.delete(item);
    }

    private void cleanupOrphanAttachment(MyDocumentsItemEntity item) {
        long otherRefs = attachmentRepo.countMessagesReferencingExcluding(
                item.getAttachmentId(), item.getMessageId());
        if (otherRefs > 0) {
            return;
        }
        attachmentRepo.findById(item.getAttachmentId()).ifPresent(attachment -> {
            log.info("Dọn object của mục mồ côi trong kho: attachmentId={}", attachment.getId());
            attachmentCleaner.deleteObjectOf(attachment);
        });
    }

    /**
     * Id không thuộc kho của người gọi là lỗi quyền, không phải "bỏ qua": client
     * đúng đắn không bao giờ gửi id như vậy, nên im lặng sẽ giấu mất bug.
     * Id không tồn tại thì khác — đó là idempotency, xử lý ở {@link #deleteItems}.
     */
    private void rejectForeignItems(String ownerId, List<String> requestedIds,
                                    List<MyDocumentsItemEntity> found) {
        var foundIds = found.stream().map(MyDocumentsItemEntity::getMessageId).toList();
        var missing = requestedIds.stream().filter(id -> !foundIds.contains(id)).toList();
        if (missing.isEmpty()) {
            return;
        }
        boolean someoneElses = itemRepo.findAllById(missing).stream()
                .anyMatch(item -> !item.getOwnerId().equals(ownerId));
        if (someoneElses) {
            throw ApiException.forbidden("NOT_STORE_OWNER",
                    "Có nội dung không thuộc kho của bạn");
        }
    }

    private List<MyDocumentsDtos.CleanupItem> toItems(List<MyDocumentsItemEntity> rows) {
        if (rows.isEmpty()) {
            return List.of();
        }
        var messages = loadMessagesById(rows);
        var attachments = loadAttachmentsById(rows);
        var liveSourceConversations = loadLiveSourceConversations(messages.values());

        var items = new ArrayList<MyDocumentsDtos.CleanupItem>(rows.size());
        for (MyDocumentsItemEntity row : rows) {
            var message = messages.get(row.getMessageId());
            var attachment = attachments.get(row.getAttachmentId());
            String sourceId = message == null ? null : message.getForwardedFromMessageId();
            items.add(new MyDocumentsDtos.CleanupItem(
                    row.getMessageId(),
                    row.getKind().wireValue(),
                    attachment == null ? null : attachment.getName(),
                    row.getSizeBytes(),
                    row.getStorageClass().name(),
                    row.getExpiresAt() == null ? null : row.getExpiresAt().toEpochMilli(),
                    row.getCreatedAt().toEpochMilli(),
                    thumbnailUrlOf(row, attachment),
                    sourceId,
                    sourceId == null ? null : liveSourceConversations.get(sourceId)));
        }
        return items;
    }

    /**
     * FR-021 — Hội thoại gốc chỉ trả về khi tin gốc còn sống. Nguồn đã bị thu
     * hồi hoặc xoá thì client ẩn hành động "về tin nhắn gốc" thay vì dẫn người
     * dùng tới một màn trống.
     */
    private Map<String, String> loadLiveSourceConversations(java.util.Collection<MessageEntity> copies) {
        var sourceIds = copies.stream()
                .map(MessageEntity::getForwardedFromMessageId)
                .filter(id -> id != null && !id.isBlank())
                .distinct()
                .toList();
        if (sourceIds.isEmpty()) {
            return Map.of();
        }
        var live = new HashMap<String, String>();
        for (MessageEntity source : messageRepo.jdbcFindAllById(sourceIds)) {
            if (source.getRecalledAt() == null && source.getDeletedAt() == null) {
                live.put(source.getId(), source.getConversationId());
            }
        }
        return live;
    }

    private Map<String, MessageEntity> loadMessagesById(List<MyDocumentsItemEntity> rows) {
        var ids = rows.stream().map(MyDocumentsItemEntity::getMessageId).toList();
        var byId = new HashMap<String, MessageEntity>();
        for (MessageEntity message : messageRepo.jdbcFindAllById(ids)) {
            byId.put(message.getId(), message);
        }
        return byId;
    }

    private Map<String, com.example.chat.chat.attachment.AttachmentEntity> loadAttachmentsById(
            List<MyDocumentsItemEntity> rows) {
        var ids = rows.stream().map(MyDocumentsItemEntity::getAttachmentId).distinct().toList();
        var byId = new HashMap<String, com.example.chat.chat.attachment.AttachmentEntity>();
        for (var attachment : attachmentRepo.findAllById(ids)) {
            byId.put(attachment.getId(), attachment);
        }
        return byId;
    }

    /** FR-020 — Ảnh và video cần link xem trước; tệp và audio thì không. */
    private String thumbnailUrlOf(MyDocumentsItemEntity row,
                                  com.example.chat.chat.attachment.AttachmentEntity attachment) {
        if (attachment == null) {
            return null;
        }
        boolean previewable = row.getKind() == MyDocumentsItemEntity.Kind.IMAGE
                || row.getKind() == MyDocumentsItemEntity.Kind.VIDEO;
        return previewable ? urlSigner.sign(attachment.getObjectKey()).url() : null;
    }

    private static int clampLimit(Integer limit) {
        if (limit == null || limit <= 0) {
            return DEFAULT_PAGE_SIZE;
        }
        return Math.min(limit, MAX_PAGE_SIZE);
    }

    /**
     * Con trỏ phân trang: cặp (khoá sắp xếp, messageId) mã hoá base64.
     *
     * <p>Cặp chứ không phải một cột đơn vì nhiều mục cùng kích thước là chuyện
     * thường — con trỏ một cột sẽ làm trang sau lặp hoặc bỏ sót chúng.
     */
    record Cursor(Long sizeBytes, Instant createdAt, String messageId) {

        static String encode(MyDocumentsItemEntity last) {
            String raw = last.getSizeBytes() + "|" + last.getCreatedAt().toEpochMilli()
                    + "|" + last.getMessageId();
            return Base64.getUrlEncoder().withoutPadding()
                    .encodeToString(raw.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        }

        static Cursor decode(String cursor) {
            if (cursor == null || cursor.isBlank()) {
                return null;
            }
            try {
                String raw = new String(Base64.getUrlDecoder().decode(cursor),
                        java.nio.charset.StandardCharsets.UTF_8);
                String[] parts = raw.split("\\|", 3);
                return new Cursor(Long.parseLong(parts[0]),
                        Instant.ofEpochMilli(Long.parseLong(parts[1])), parts[2]);
            } catch (RuntimeException e) {
                throw ApiException.badRequest("INVALID_CURSOR", "Con trỏ phân trang không hợp lệ");
            }
        }
    }
}
