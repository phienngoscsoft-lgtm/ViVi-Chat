package com.example.chat.chat.userstate;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Delete-for-me persist (US3 — FR-016..FR-021, FR-034).
 *
 * Tin hidden không bị xoá ở DB messages — chỉ ghi vào `user_message_hidden`
 * để filter ra khi caller load history (FR-018). Peer KHÔNG bị ảnh hưởng
 * (FR-017): không có event nào lên kênh hội thoại.
 *
 * Batch atomic: nếu bất kỳ id vi phạm (không thuộc hội thoại caller) → toàn
 * batch fail 404, 0 row insert (FR-020).
 *
 * Bookmark của tin vừa ẩn KHÔNG bị xoá mà chỉ thôi hiện trong danh sách
 * (anti-join ở {@code MessageBookmarkRepository}) — nhờ vậy hoàn tác ẩn trả lại
 * đúng trạng thái cũ thay vì mất dấu đánh dấu vĩnh viễn (FR-034).
 *
 * Mọi thay đổi đều publish lên kênh cá nhân {@code system:<callerId>} để các
 * thiết bị khác của CHÍNH user cập nhật ngay — vẫn không lộ gì cho người khác.
 */
@Service
public class HiddenMessageService {

    private final MessageRepository messageRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserMessageHiddenRepository hiddenRepo;
    private final OutboxService outboxService;
    private final AppProperties props;

    public HiddenMessageService(MessageRepository messageRepo,
                                ConversationMemberRepository memberRepo,
                                UserMessageHiddenRepository hiddenRepo,
                                OutboxService outboxService,
                                AppProperties props) {
        this.messageRepo = messageRepo;
        this.memberRepo = memberRepo;
        this.hiddenRepo = hiddenRepo;
        this.outboxService = outboxService;
        this.props = props;
    }

    @Transactional
    public void hideSingle(String callerId, String messageId) {
        MessageEntity msg = messageRepo.jdbcFindById(messageId)
                .orElseThrow(() -> ApiException.notFound("Message not found"));
        ensureMember(msg.getConversationId(), callerId);

        Instant now = Instant.now();
        if (!hiddenRepo.existsByUserIdAndMessageId(callerId, messageId)) {
            hiddenRepo.save(new UserMessageHiddenEntity(callerId, messageId, now));
        }
        publishToOwnDevices(callerId, "message.hidden",
                msg.getConversationId(), List.of(messageId), now);
    }

    @Transactional
    public HiddenDtos.HideBatchResponse hideBatch(String callerId, List<String> messageIds) {
        int max = props.messageActions().hide().maxPerBatch();
        if (messageIds == null || messageIds.isEmpty()) {
            throw ApiException.badRequest("VALIDATION_FAILED", "messageIds is required");
        }
        if (messageIds.size() > max) {
            throw ApiException.badRequest("BATCH_TOO_LARGE",
                    "Batch exceeds limit of " + max + " messages");
        }

        // Validate atomic: load tất cả + check member của từng conversation.
        // Distinct để vô hiệu duplicate trong batch.
        Set<String> distinctIds = new HashSet<>(messageIds);
        var loaded = messageRepo.jdbcFindAllById(List.copyOf(distinctIds));
        if (loaded.size() != distinctIds.size()) {
            // Có id không tồn tại
            throw ApiException.notFound("One or more messages not found");
        }
        Set<String> conversationIds = new HashSet<>();
        for (var m : loaded) conversationIds.add(m.getConversationId());
        for (var convId : conversationIds) {
            var key = new ConversationMemberEntity.Key(convId, callerId);
            if (memberRepo.findById(key).isEmpty()) {
                throw ApiException.notFound("One or more messages not found");
            }
        }

        // Insert/skip duplicates. Đếm số row thực sự được hide (chưa hide trước đó).
        Instant now = Instant.now();
        int newlyHidden = 0;
        for (var id : distinctIds) {
            if (!hiddenRepo.existsByUserIdAndMessageId(callerId, id)) {
                hiddenRepo.save(new UserMessageHiddenEntity(callerId, id, now));
                newlyHidden++;
            }
        }

        publishPerConversation(callerId, "message.hidden", loaded, now);
        return new HiddenDtos.HideBatchResponse(newlyHidden);
    }

    /**
     * Hoàn tác ẩn: bỏ đánh dấu ẩn cho (caller, message). Idempotent — tin chưa
     * từng ẩn thì bỏ qua, không lỗi. Trả số tin thực sự hiện lại.
     *
     * Chỉ đảo được thao tác ẩn của chính caller; không đụng tới tin đã bị người
     * gửi thu hồi hay đã xoá cứng — những tin đó vẫn nằm ngoài lịch sử.
     */
    @Transactional
    public HiddenDtos.UnhideBatchResponse unhideBatch(String callerId, List<String> messageIds) {
        if (messageIds == null || messageIds.isEmpty()) {
            throw ApiException.badRequest("VALIDATION_FAILED", "messageIds is required");
        }
        int max = props.messageActions().hide().maxPerBatch();
        Set<String> distinctIds = new LinkedHashSet<>(messageIds);
        if (distinctIds.size() > max) {
            throw ApiException.badRequest("BATCH_TOO_LARGE",
                    "Batch exceeds limit of " + max + " messages");
        }

        var loaded = messageRepo.jdbcFindAllById(List.copyOf(distinctIds));
        if (loaded.size() != distinctIds.size()) {
            throw ApiException.notFound("One or more messages not found");
        }
        for (var m : loaded) {
            ensureMember(m.getConversationId(), callerId);
        }

        int restored = 0;
        for (var id : distinctIds) {
            if (hiddenRepo.existsByUserIdAndMessageId(callerId, id)) {
                hiddenRepo.deleteById(new UserMessageHiddenEntity.Key(callerId, id));
                restored++;
            }
        }

        publishPerConversation(callerId, "message.unhidden", loaded, Instant.now());
        return new HiddenDtos.UnhideBatchResponse(restored);
    }

    private void ensureMember(String conversationId, String userId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (memberRepo.findById(key).isEmpty()) {
            throw ApiException.notFound("Message not found");
        }
    }

    /** Gom tin theo hội thoại rồi phát một event cho mỗi hội thoại liên quan. */
    private void publishPerConversation(String callerId, String type,
                                        List<MessageEntity> messages, Instant at) {
        Map<String, List<String>> idsByConversation = new java.util.LinkedHashMap<>();
        for (var m : messages) {
            idsByConversation
                    .computeIfAbsent(m.getConversationId(), k -> new java.util.ArrayList<>())
                    .add(m.getId());
        }
        idsByConversation.forEach((conversationId, ids) ->
                publishToOwnDevices(callerId, type, conversationId, ids, at));
    }

    /**
     * Phát lên kênh cá nhân {@code system:<callerId>} — chỉ các thiết bị của
     * chính người thao tác nhận được, đúng tinh thần "chỉ ở phía tôi" (FR-017,
     * FR-019: không có event nào lên kênh hội thoại).
     *
     * RT-01 — qua outbox, bắn sau AFTER_COMMIT.
     */
    private void publishToOwnDevices(String callerId, String type, String conversationId,
                                     List<String> messageIds, Instant at) {
        outboxService.saveEvent(ChannelNames.system(callerId), Map.of(
                "type", type,
                "conversationId", conversationId,
                "messageIds", messageIds,
                "at", at.toEpochMilli()
        ));
    }
}
