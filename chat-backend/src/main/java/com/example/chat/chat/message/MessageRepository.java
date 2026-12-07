package com.example.chat.chat.message;

import org.springframework.data.domain.Limit;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface MessageRepository extends JpaRepository<MessageEntity, String>, MessageRepositoryCustom {

    // Feature 003 — Filter "delete-for-me" qua anti-join với user_message_hidden.
    // Native query vì JPQL không có entity Hidden trong scope tại thời điểm gọi
    // (hoặc để giữ logic filter ở repository layer, độc lập với entity Hidden).
    // Tin bị recall vẫn trả về (entity.text = null sau khi RecallService update).
    @Query(value = """
        SELECT m.* FROM messages m
        WHERE m.conversation_id = :conversationId
          AND m.deleted_at IS NULL
          AND NOT EXISTS (
              SELECT 1 FROM user_message_hidden h
              WHERE h.user_id = :viewerId AND h.message_id = m.id
          )
        ORDER BY m.created_at DESC, m.id DESC
        LIMIT :limit
        """, nativeQuery = true)
    List<MessageEntity> findHistoryHead(
            @Param("conversationId") String conversationId,
            @Param("viewerId") String viewerId,
            @Param("limit") int limit);

    @Query(value = """
        SELECT m.* FROM messages m
        WHERE m.conversation_id = :conversationId
          AND m.deleted_at IS NULL
          AND (m.created_at < :before OR (m.created_at = :before AND (:beforeId IS NULL OR m.id < :beforeId)))
          AND NOT EXISTS (
              SELECT 1 FROM user_message_hidden h
              WHERE h.user_id = :viewerId AND h.message_id = m.id
          )
        ORDER BY m.created_at DESC, m.id DESC
        LIMIT :limit
        """, nativeQuery = true)
    List<MessageEntity> findHistoryBefore(
            @Param("conversationId") String conversationId,
            @Param("viewerId") String viewerId,
            @Param("before") Instant before,
            @Param("beforeId") String beforeId,
            @Param("limit") int limit);



    @Query(value = "SELECT m.id FROM messages m WHERE m.conversation_id = :conversationId AND m.deleted_at IS NULL ORDER BY m.created_at DESC LIMIT 1", nativeQuery = true)
    Optional<String> findLatestMessageId(@Param("conversationId") String conversationId);

    /** Tin ĐẾN (do người khác {@code viewerId} gửi) mới nhất — dùng cho "đánh dấu chưa đọc". */
    @Query(value = "SELECT m.id FROM messages m WHERE m.conversation_id = :conversationId AND m.sender_id <> :viewerId AND m.deleted_at IS NULL ORDER BY m.created_at DESC LIMIT 1", nativeQuery = true)
    Optional<String> findLatestInboundMessageId(@Param("conversationId") String conversationId,
                                                @Param("viewerId") String viewerId);

    /** Tin mới nhất (mọi người gửi) có {@code created_at} trước mốc {@code before}. */
    @Query(value = "SELECT m.id FROM messages m WHERE m.conversation_id = :conversationId AND m.deleted_at IS NULL AND m.created_at < :before ORDER BY m.created_at DESC LIMIT 1", nativeQuery = true)
    Optional<String> findLatestMessageIdBefore(@Param("conversationId") String conversationId,
                                               @Param("before") Instant before);

    /**
     * Đã có tin nhắn do người dùng gửi trong conversation chưa (bỏ qua tin hệ thống
     * như "Nhóm đã được tạo"). Dùng để nhận biết TIN NHẮN ĐẦU TIÊN của room — gọi
     * TRƯỚC khi persist tin hiện tại: {@code false} nghĩa là tin sắp gửi là tin đầu.
     */
    @Query(value = "SELECT EXISTS(SELECT 1 FROM messages m WHERE m.conversation_id = :conversationId AND m.content_type <> :systemType)", nativeQuery = true)
    boolean existsNonSystemMessage(@Param("conversationId") String conversationId, @Param("systemType") String systemType);

    default boolean hasUserMessages(String conversationId) {
        return existsNonSystemMessage(conversationId, MessageContentType.SYSTEM);
    }

    /**
     * Một lô tin {@link MessageGcJob} còn phải xử lý: tin đã xoá mềm quá hạn, và tin
     * thu hồi quá hạn còn giữ tham chiếu tệp. Xếp theo {@code (created_at, id)} và bắt
     * đầu SAU con trỏ {@code (afterCreatedAt, afterId)} — job đi hết bảng bằng các lô
     * nối tiếp, không nạp tất cả một lần.
     *
     * <p>Phân trang bằng con trỏ chứ không bằng offset: tin dọn lỗi vẫn nằm lại trong
     * bảng, offset sẽ lệch còn con trỏ thì đi qua chúng. Điều kiện khớp partial index
     * {@code idx_messages_gc_candidates} (V73) nên không quét các tin còn sống.
     */
    @Query("""
            SELECT m FROM MessageEntity m
            WHERE m.createdAt < :before
              AND ((m.deletedAt IS NOT NULL AND m.deletedAt < :before)
                   OR (m.recalledAt IS NOT NULL AND m.recalledAt < :before AND m.metadata IS NOT NULL))
              AND (m.createdAt > :afterCreatedAt
                   OR (m.createdAt = :afterCreatedAt AND m.id > :afterId))
            ORDER BY m.createdAt, m.id
            """)
    List<MessageEntity> findGcCandidatesOlderThan(@Param("before") Instant before,
                                                  @Param("afterCreatedAt") Instant afterCreatedAt,
                                                  @Param("afterId") String afterId,
                                                  Limit limit);

    /**
     * Feature 044 — tin quá hạn giữ theo chính sách công ty, BẤT KỂ trạng thái (còn sống,
     * xoá mềm, thu hồi). Điều kiện {@code createdAt < :before} cũng là khoá phân vùng nên
     * Postgres chỉ quét các partition cũ. Phân trang bằng con trỏ như
     * {@link #findGcCandidatesOlderThan}.
     */
    @Query("""
            SELECT m FROM MessageEntity m
            WHERE m.createdAt < :before
              AND (m.createdAt > :afterCreatedAt
                   OR (m.createdAt = :afterCreatedAt AND m.id > :afterId))
            ORDER BY m.createdAt, m.id
            """)
    List<MessageEntity> findCreatedBefore(@Param("before") Instant before,
                                          @Param("afterCreatedAt") Instant afterCreatedAt,
                                          @Param("afterId") String afterId,
                                          Limit limit);

    /** Feature 045 — lịch sử một hội thoại theo thứ tự thời gian (bỏ tin đã xoá), phân trang con trỏ. */
    @Query("""
            SELECT m FROM MessageEntity m
            WHERE m.conversationId = :conversationId
              AND m.deletedAt IS NULL
              AND (m.createdAt > :afterCreatedAt
                   OR (m.createdAt = :afterCreatedAt AND m.id > :afterId))
            ORDER BY m.createdAt, m.id
            """)
    List<MessageEntity> findConversationPageAfter(@Param("conversationId") String conversationId,
                                                  @Param("afterCreatedAt") Instant afterCreatedAt,
                                                  @Param("afterId") String afterId,
                                                  Limit limit);

    /** Feature 045 — mọi tin một người đã gửi (mọi trạng thái), phân trang con trỏ — để xoá dữ liệu. */
    @Query("""
            SELECT m FROM MessageEntity m
            WHERE m.senderId = :senderId
              AND (m.createdAt > :afterCreatedAt
                   OR (m.createdAt = :afterCreatedAt AND m.id > :afterId))
            ORDER BY m.createdAt, m.id
            """)
    List<MessageEntity> findSentByAfter(@Param("senderId") String senderId,
                                        @Param("afterCreatedAt") Instant afterCreatedAt,
                                        @Param("afterId") String afterId,
                                        Limit limit);

    /**
     * Bỏ tham chiếu tệp khỏi một tin đã thu hồi, sau khi {@link MessageGcJob} đã xoá tệp.
     * Dòng tin vẫn ở lại để lịch sử còn hiện "Tin nhắn đã được thu hồi"; metadata NULL
     * cũng đưa tin ra khỏi {@code idx_messages_gc_candidates} nên job không quét lại.
     */
    @Modifying
    @Transactional
    @Query(value = "UPDATE messages SET metadata = NULL "
            + "WHERE id = :id AND created_at = :createdAt AND recalled_at IS NOT NULL", nativeQuery = true)
    int forgetStorageReferenceOfRecalled(@Param("id") String id, @Param("createdAt") Instant createdAt);

    /**
     * Tin trả lời chép sẵn trích đoạn tin gốc ({@code reply_to_snippet}). Tin gốc bị thu
     * hồi thì trích đoạn đó cũng phải đi — API vốn đã giấu, nhưng dữ liệu vẫn nằm trong
     * DB và backup (rà soát DB 2026-09-26). Cờ {@code reply_to_is_recalled} để payload
     * biết tin gốc đã thu hồi mà không phải nạp lại tin gốc.
     *
     * @return số tin trả lời vừa được xoá trích đoạn
     */
    @Modifying(flushAutomatically = true)
    @Query(value = "UPDATE messages SET reply_to_snippet = NULL, reply_to_is_recalled = true "
            + "WHERE reply_to_message_id = :messageId", nativeQuery = true)
    int forgetSnippetsQuotingRecalled(@Param("messageId") String messageId);

    /**
     * Xoá mềm toàn bộ tin của một hội thoại — dùng khi trưởng nhóm giải tán nhóm.
     *
     * <p>Xoá mềm chứ không xoá cứng để {@link MessageGcJob} dọn theo cùng một
     * chính sách giữ dữ liệu như mọi tin đã xoá khác, thay vì để việc xoá hàng
     * chục nghìn dòng phân vùng nằm ngay trong request của người dùng.
     *
     * @return số tin vừa bị đánh dấu xoá
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(value = "UPDATE messages SET deleted_at = :deletedAt "
            + "WHERE conversation_id = :conversationId AND deleted_at IS NULL", nativeQuery = true)
    int softDeleteAllInConversation(@Param("conversationId") String conversationId,
                                    @Param("deletedAt") Instant deletedAt);

    /**
     * Làm mới tên người gửi trong MỌI khối trích dẫn trỏ tới {@code senderId} sau
     * khi người đó đổi tên hiển thị.
     *
     * <p>Cập nhật bản sao thay vì bỏ cột và JOIN lúc đọc: {@code buildPayload}
     * chạy trong vòng lặp mỗi trang lịch sử, tra tên tại đó sẽ thành N+1.
     *
     * @return số khối trích dẫn vừa được làm mới
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(value = "UPDATE messages SET reply_to_sender_name = :displayName "
            + "WHERE reply_to_sender_id = :senderId AND reply_to_sender_name <> :displayName",
            nativeQuery = true)
    int refreshReplySenderName(@Param("senderId") String senderId,
                               @Param("displayName") String displayName);
}

