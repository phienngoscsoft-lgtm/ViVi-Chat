package com.example.chat.chat.message;

import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Điểm chịu trách nhiệm DUY NHẤT cho việc xoá cứng (hard-delete) một tin nhắn khỏi DB.
 *
 * <p>Bảng {@code messages} đã được partition theo {@code created_at} (V27), nên Postgres
 * không cho phép các bảng con giữ khoá ngoại vật lý trỏ tới {@code messages(id)}. Vì vậy V27
 * đã DROP toàn bộ FK từ {@code message_reactions / message_bookmarks / user_message_hidden /
 * message_pins / message_pin_events} và cột {@code messages.reply_to_message_id} mà không tái
 * tạo. Hệ quả: mọi đường hard-delete message BẮT BUỘC phải tự dọn dữ liệu con, nếu không sẽ
 * để lại bản ghi mồ côi (orphan).
 *
 * <p>Thay vì lặp lại bước dọn con ở từng nơi (dễ bỏ sót), mọi caller phải xoá message qua
 * {@link #purge(String, Instant)} để ràng buộc "dọn đủ con rồi mới xoá message" luôn được đảm bảo.
 */
@Service
public class MessagePurgeService {

    private final MessageRepository messageRepo;

    @PersistenceContext
    private EntityManager em;

    public MessagePurgeService(MessageRepository messageRepo) {
        this.messageRepo = messageRepo;
    }

    /**
     * Xoá cứng một tin nhắn kèm toàn bộ dữ liệu con tham chiếu tới nó, trong cùng một transaction.
     *
     * @param messageId id tin nhắn cần xoá
     * @param createdAt thời điểm tạo (khoá phân vùng) — dùng để nhắm đúng partition khi xoá
     */
    @Transactional
    public void purge(String messageId, Instant createdAt) {
        deleteChildren(messageId);
        messageRepo.jdbcDelete(messageId, createdAt);
    }

    /**
     * Dọn mọi dữ liệu con trỏ tới tin nhắn — thay cho FK ON DELETE CASCADE đã bị gỡ ở V27.
     * Reply trỏ tới tin nhắn này được set null thay vì xoá (giữ lại tin nhắn trả lời).
     */
    private void deleteChildren(String messageId) {
        em.createQuery("delete from MessageReactionEntity r where r.id.messageId = :messageId")
                .setParameter("messageId", messageId).executeUpdate();
        em.createQuery("delete from MessageBookmarkEntity b where b.id.messageId = :messageId")
                .setParameter("messageId", messageId).executeUpdate();
        em.createQuery("delete from UserMessageHiddenEntity h where h.id.messageId = :messageId")
                .setParameter("messageId", messageId).executeUpdate();
        em.createQuery("delete from MessagePinEntity p where p.messageId = :messageId")
                .setParameter("messageId", messageId).executeUpdate();
        em.createQuery("delete from MessagePinEventEntity e where e.messageId = :messageId")
                .setParameter("messageId", messageId).executeUpdate();
        em.createQuery("update MessageEntity m set m.replyToMessageId = null where m.replyToMessageId = :messageId")
                .setParameter("messageId", messageId).executeUpdate();
        deleteAttachedPoll(messageId);
    }

    /**
     * Bình chọn gắn với tin qua {@code messages.metadata.poll_id} (không có FK theo
     * chiều nào), nên tin biến mất mà không dọn thì poll + lựa chọn + phiếu bầu ở
     * lại vĩnh viễn và vẫn hiện ở bảng tin hội thoại. Phải tra id TRƯỚC khi xoá tin.
     */
    private void deleteAttachedPoll(String messageId) {
        var pollIds = em.createNativeQuery(
                        "select m.metadata->>'poll_id' from messages m "
                                + "where m.id = :messageId and m.metadata->>'poll_id' is not null")
                .setParameter("messageId", messageId)
                .getResultList();
        for (Object raw : pollIds) {
            String pollId = (String) raw;
            em.createQuery("delete from PollVoteEntity v where v.pollId = :pollId")
                    .setParameter("pollId", pollId).executeUpdate();
            em.createQuery("delete from PollOptionEntity o where o.pollId = :pollId")
                    .setParameter("pollId", pollId).executeUpdate();
            em.createQuery("delete from PollEntity p where p.id = :pollId")
                    .setParameter("pollId", pollId).executeUpdate();
        }
    }
}
