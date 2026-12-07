package com.example.chat.chat.conversation;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface ConversationMemberRepository
        extends JpaRepository<ConversationMemberEntity, ConversationMemberEntity.Key> {

    @Query("select m from ConversationMemberEntity m where m.id.conversationId = :conversationId")
    List<ConversationMemberEntity> findByConversationId(
            @Param("conversationId") String conversationId);

    /** Feature 028 — các hội thoại mà user này đang gán một thẻ phân loại cụ thể. */
    @Query("select m from ConversationMemberEntity m " +
           "where m.id.userId = :userId and m.assignedTagId = :tagId")
    List<ConversationMemberEntity> findByUserIdAndAssignedTagId(
            @Param("userId") String userId, @Param("tagId") String tagId);

    /**
     * Feature 015 — tập hợp tất cả userId có ít nhất 1 conversation chung với
     * {@code userId} (kể cả chính {@code userId}). Dùng cho fan-out sự kiện
     * avatar_updated.
     */
    @Query("select distinct other.id.userId " +
           "from ConversationMemberEntity me, ConversationMemberEntity other " +
           "where me.id.userId = :userId " +
           "and other.id.conversationId = me.id.conversationId")
    List<String> findPeerUserIds(@Param("userId") String userId);

    /** Feature 045 — mọi hội thoại người này đang là thành viên (để xuất dữ liệu). */
    @Query("select m.id.conversationId from ConversationMemberEntity m where m.id.userId = :userId")
    List<String> findConversationIdsOfUser(@Param("userId") String userId);

    /**
     * Tiến mốc đọc tới tin cho trước — CHỈ khi tin đó mới hơn mốc hiện có; phép so
     * nằm ngay trong câu UPDATE.
     *
     * <p>Vì sao không đọc entity, so trong Java rồi lưu: hai lượt đánh dấu gần nhau
     * (hai thiết bị, hoặc request tới lệch thứ tự) cùng đọc mốc cũ, lượt ghi sau
     * thắng dù tin của nó cũ hơn — mốc đọc bị lùi và badge chưa đọc hiện lại (rà
     * soát DB 2026-09-26). Ở đây Postgres khoá dòng và đánh giá lại điều kiện trên
     * bản mới nhất, nên mốc chỉ tiến.
     *
     * @return 1 nếu mốc đã tiến, 0 nếu mốc hiện có đã ở tin này hoặc mới hơn
     */
    @Modifying
    @Query(value = """
            update conversation_members
            set last_read_message_id = :messageId,
                last_read_at = :messageCreatedAt
            where conversation_id = :conversationId
              and user_id = :userId
              and (last_read_at is null or last_read_at < :messageCreatedAt)
            """, nativeQuery = true)
    int advanceLastRead(@Param("conversationId") String conversationId,
                        @Param("userId") String userId,
                        @Param("messageId") String messageId,
                        @Param("messageCreatedAt") Instant messageCreatedAt);

    // DB-01 — ghi đồng thời last_read_message_id và last_read_at (denormalize)
    // từ tin nhắn mới nhất của mỗi hội thoại. Hội thoại chưa có tin nhắn nào →
    // lateral không trả dòng → member đó không bị đụng (giữ nguyên giá trị cũ).
    @Modifying
    @Query(value = """
            update conversation_members cm
            set last_read_message_id = latest.id,
                last_read_at = latest.created_at
            from conversation_members cm2
            cross join lateral (
                select m.id, m.created_at
                from messages m
                where m.conversation_id = cm2.conversation_id
                  and m.deleted_at is null
                order by m.created_at desc
                limit 1
            ) latest
            where cm2.user_id = :userId
              and cm.conversation_id = cm2.conversation_id
              and cm.user_id = cm2.user_id
            """, nativeQuery = true)
    int markAllAsRead(@Param("userId") String userId);
}
