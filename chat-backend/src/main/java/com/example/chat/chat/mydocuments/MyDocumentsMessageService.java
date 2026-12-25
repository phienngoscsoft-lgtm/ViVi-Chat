package com.example.chat.chat.mydocuments;

import com.example.chat.chat.bookmark.MessageBookmarkRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.linkpreview.LinkPreviewTaskPayload;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageHistoryWindow;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.common.task.BackgroundTaskService;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import reactor.core.publisher.Mono;

import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Feature 030 — Gửi và đọc nội dung trong kho cá nhân.
 *
 * <p>Phần lưu tin dùng chung {@link MessageService} với DM và nhóm; ở đây chỉ
 * khác ba điểm: đích luôn là kho của chính người gọi (không nhận id từ client),
 * kênh phát là {@code chat:self:<userId>}, và không có bước gắn tên người gửi
 * cho preview — trong kho chỉ có một người.
 */
@Service
public class MyDocumentsMessageService {

    /** Số tin mỗi trang khi client không nói gì. */
    private static final int DEFAULT_HISTORY_LIMIT = 30;
    private static final int MAX_HISTORY_LIMIT = 100;

    private final MyDocumentsProvisioningService provisioningService;
    private final MessageService messageService;
    private final MessageRepository messageRepo;
    private final OutboxService outboxService;
    private final BackgroundTaskService backgroundTaskService;
    private final MyDocumentsItemWriter itemWriter;
    private final MyDocumentsItemRepository itemRepo;
    private final MessageBookmarkRepository bookmarkRepo;

    public MyDocumentsMessageService(MyDocumentsProvisioningService provisioningService,
                                     MessageService messageService,
                                     MessageRepository messageRepo,
                                     OutboxService outboxService,
                                     BackgroundTaskService backgroundTaskService,
                                     MyDocumentsItemWriter itemWriter,
                                     MyDocumentsItemRepository itemRepo,
                                     MessageBookmarkRepository bookmarkRepo) {
        this.provisioningService = provisioningService;
        this.messageService = messageService;
        this.messageRepo = messageRepo;
        this.outboxService = outboxService;
        this.backgroundTaskService = backgroundTaskService;
        this.itemWriter = itemWriter;
        this.itemRepo = itemRepo;
        this.bookmarkRepo = bookmarkRepo;
    }

    /**
     * Gửi nội dung thẳng vào kho (FR-012).
     *
     * <p>Không sinh thông báo đẩy: {@code MessagePushHandler} bỏ qua kênh
     * {@code chat:self:*} (FR-007).
     */
    @Transactional
    public Mono<DmDtos.MessagePayload> send(String senderId, DmDtos.SendMessageRequest req) {
        var store = provisioningService.getOrCreate(senderId);
        var persisted = messageService.persist(store.getId(), senderId, req);
        if (persisted.replayed()) {
            // Gửi lại cùng clientMessageId: mục dung lượng, link preview, realtime đã
            // ghi ở lần lưu đầu — ghi lại là đo dung lượng hai lần.
            return Mono.just(withStorageClass(messageService.buildPayload(
                    persisted.message(), senderId, store.getId(), List.of(),
                    persisted.parent(), false)));
        }
        var channel = ChannelNames.self(senderId);

        // Feature 031 — Tin có file thì ghi mục chiếm dung lượng, cùng transaction
        // với việc lưu tin: không được có tin trong kho mà không được đo.
        itemWriter.record(persisted.message(), senderId);

        var payload = withStorageClass(messageService.buildPayload(
                persisted.message(), senderId, store.getId(), List.of(),
                persisted.parent(), false));

        // Link gửi vào kho cũng cần thẻ xem trước — kho là nơi người dùng cất
        // link để đọc sau, thiếu thẻ thì chỉ còn một dãy URL trần.
        if (payload.linkPreview() == null && persisted.message().getFirstUrl() != null) {
            backgroundTaskService.enqueue("LINK_PREVIEW", new LinkPreviewTaskPayload(
                    persisted.message().getId(),
                    persisted.message().getFirstUrl(),
                    channel));
        }

        outboxService.saveEvent(channel, payload);
        return Mono.just(payload);
    }

    /**
     * Đọc lịch sử kho — nguồn dữ liệu của tab "Tất cả" (FR-015).
     *
     * <p>{@code until} phục vụ nhảy tới một tin cụ thể bằng một request, giống
     * đường lịch sử của DM và nhóm.
     */
    @Transactional
    public List<DmDtos.MessagePayload> history(String callerId, String before,
                                               Integer limit, String until) {
        var store = provisioningService.getOrCreate(callerId);
        int pageSize = clampLimit(limit);
        var rows = MessageHistoryWindow.load(
                messageRepo, store.getId(), callerId, before, until,
                null /* kho cá nhân chỉ có một thành viên */, pageSize).rows();

        var bookmarkedIds = bookmarkedIdsOf(rows, callerId);
        return rows.stream()
                .map(message -> withStorageClass(messageService.buildPayload(
                        message, callerId, store.getId(), List.of(), null,
                        bookmarkedIds.contains(message.getId()))))
                .toList();
    }

    /** Tra một lần cho cả trang — hỏi từng tin là N+1 truy vấn. */
    private Set<String> bookmarkedIdsOf(List<MessageEntity> rows, String callerId) {
        if (rows.isEmpty()) {
            return Set.of();
        }
        var messageIds = rows.stream().map(MessageEntity::getId).toList();
        return new HashSet<>(bookmarkRepo.findBookmarkedMessageIds(callerId, messageIds));
    }

    /**
     * Feature 031 (FR-012) — Gắn diện lưu trữ vào payload để client vẽ nhãn
     * "còn N ngày" trên mục lưu tạm.
     *
     * <p>Chỉ tin có file mới có mục trong kho, nên tin không kèm file đi qua đây
     * nguyên vẹn. Đường publish tin mới và đường đọc lịch sử dùng chung hàm này:
     * bỏ sót đường publish thì thiết bị khác thấy tin lưu tạm mà không có nhãn
     * cho tới lần tải lại.
     */
    private DmDtos.MessagePayload withStorageClass(DmDtos.MessagePayload payload) {
        if (payload.attachment() == null) {
            return payload;
        }
        var item = itemRepo.findById(payload.id()).orElse(null);
        if (item == null) {
            return payload;
        }
        var attachment = payload.attachment().withStorage(
                item.getStorageClass().name(),
                item.getExpiresAt() == null ? null : item.getExpiresAt().toEpochMilli());
        return payload.withAttachment(attachment);
    }

    private int clampLimit(Integer limit) {
        if (limit == null || limit <= 0) {
            return DEFAULT_HISTORY_LIMIT;
        }
        return Math.min(limit, MAX_HISTORY_LIMIT);
    }
}
