package com.example.chat.chat.reaction;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Xử lý toggle reaction (Zalo-style: 1 user / 1 reaction / 1 message).
 *
 * Luồng:
 *  1. Resolve message → conversation;
 *  2. Verify caller là member của conversation (chống cross-user attack);
 *  3. Upsert/delete trong `message_reactions`;
 *  4. Publish event lên channel realtime tương ứng với conversation;
 *  5. Trả snapshot reactions hiện tại của message để caller cập nhật UI.
 */
@Service
public class ReactionService {

    private final MessageRepository messageRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final MessageReactionRepository reactionRepo;
    private final OutboxService outboxService;

    public ReactionService(MessageRepository messageRepo,
                           ConversationRepository conversationRepo,
                           ConversationMemberRepository memberRepo,
                           MessageReactionRepository reactionRepo,
                           OutboxService outboxService) {
        this.messageRepo = messageRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.reactionRepo = reactionRepo;
        this.outboxService = outboxService;
    }

    @Transactional
    public ReactionDtos.ReactionsResponse setReaction(String userId, String messageId, String emoji) {
        // FOR SHARE: thu hồi cùng lúc phải chờ lượt thả cảm xúc này commit, nếu không
        // bước xoá cảm xúc của nó bỏ sót dòng vừa chèn (rà soát DB 2026-09-26).
        MessageEntity message = messageRepo.jdbcFindByIdForShare(messageId)
                .orElseThrow(() -> ApiException.notFound("Message not found"));

        ConversationEntity conv = conversationRepo.findById(message.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));

        ensureMember(conv.getId(), userId);

        String channel = resolveChannel(conv);
        var key = new MessageReactionEntity.Key(messageId, userId);
        Instant now = Instant.now();

        String normalized = (emoji == null || emoji.isBlank()) ? null : emoji.trim();
        if (normalized != null && message.isRecalled()) {
            throw ApiException.conflict("MESSAGE_RECALLED", "Không thể thả cảm xúc vào tin nhắn đã thu hồi");
        }
        if (normalized == null) {
            reactionRepo.deleteById(key);
        } else {
            var existing = reactionRepo.findById(key).orElse(null);
            if (existing == null) {
                reactionRepo.save(new MessageReactionEntity(messageId, userId, normalized, now));
            } else if (!normalized.equals(existing.getEmoji())) {
                existing.setEmoji(normalized);
                reactionRepo.save(existing);
            }
        }

        var event = ReactionDtos.ReactionEvent.of(messageId, userId, normalized, now.toEpochMilli());
        // RT-01 — Đưa event qua outbox (bắn sau AFTER_COMMIT, không "tin ma" khi
        // rollback). Reaction không phát push (event type != "message").
        outboxService.saveEvent(channel, event);

        return new ReactionDtos.ReactionsResponse(messageId, snapshot(List.of(messageId)).getOrDefault(messageId, List.of()));
    }

    /**
     * Bulk-load reactions cho một tập message — phục vụ history endpoint.
     * Map messageId → danh sách reaction (đã sort theo createdAt asc).
     */
    public Map<String, List<ReactionDtos.ReactionView>> snapshot(Collection<String> messageIds) {
        if (messageIds.isEmpty()) return Map.of();
        var rows = reactionRepo.findByMessageIds(messageIds);
        var out = new HashMap<String, List<ReactionDtos.ReactionView>>();
        for (var r : rows) {
            out.computeIfAbsent(r.getMessageId(), k -> new java.util.ArrayList<>())
                    .add(new ReactionDtos.ReactionView(r.getUserId(), r.getEmoji(), r.getCreatedAt().toEpochMilli()));
        }
        return out;
    }

    private void ensureMember(String conversationId, String userId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (memberRepo.findById(key).isEmpty()) {
            // Trả 404 thay vì 403 để không lộ "message tồn tại nhưng bạn không có quyền".
            throw ApiException.notFound("Message not found");
        }
    }

    private String resolveChannel(ConversationEntity conv) {
        if ("dm".equals(conv.getType()) && conv.getDmKey() != null) {
            return "chat:dm:" + conv.getDmKey();
        }
        if ("room".equals(conv.getType())) {
            return "chat:room:" + conv.getId();
        }
        throw ApiException.badRequest("UNSUPPORTED", "Reactions are only supported in DM and Room conversations");
    }
}
