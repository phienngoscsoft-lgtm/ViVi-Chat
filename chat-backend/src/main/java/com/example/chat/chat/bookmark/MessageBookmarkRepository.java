package com.example.chat.chat.bookmark;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

/**
 * Bookmark cá nhân. Mọi truy vấn đọc đều loại tin mà chính user đã "xoá ở phía
 * tôi" (FR-034): bookmark của một tin đã ẩn thì vô nghĩa, nhưng row vẫn được
 * GIỮ để thao tác ẩn có thể hoàn tác mà không mất dấu đánh dấu cũ.
 *
 * <p>Danh sách và hạn mức còn loại thêm tin nằm trước mốc "xoá lịch sử" của
 * chính user ({@link #VISIBLE}). Riêng {@link #findBookmarkedMessageIds} chỉ
 * được gọi với tin của một trang lịch sử — vốn đã lọc mốc đó — nên không lặp lại.
 */
public interface MessageBookmarkRepository
        extends JpaRepository<MessageBookmarkEntity, MessageBookmarkEntity.Key> {

    /** Điều kiện dùng lại ở mọi truy vấn đọc — tin chưa bị chính user ẩn. */
    String NOT_HIDDEN = " and not exists ("
            + "select 1 from UserMessageHiddenEntity h "
            + "where h.id.userId = b.id.userId and h.id.messageId = b.id.messageId)";

    /**
     * Tin gửi từ mốc "xoá lịch sử" / "xoá hội thoại" ({@code history_cleared_at})
     * của chính user trở về trước: khung chat đã ẩn nên bookmark trỏ vào đó bấm
     * không mở được. So sánh {@code <=} khớp với truy vấn lịch sử (chỉ trả tin
     * {@code created_at > mốc}). Row vẫn giữ như {@link #NOT_HIDDEN}.
     */
    String NOT_BEFORE_HISTORY_CLEARED = " and not exists ("
            + "select 1 from MessageEntity m, ConversationMemberEntity cm "
            + "where m.id = b.id.messageId "
            + "and cm.id.conversationId = m.conversationId and cm.id.userId = b.id.userId "
            + "and cm.historyClearedAt is not null and m.createdAt <= cm.historyClearedAt)";

    /** Bookmark người dùng còn mở được từ danh sách "Tin nhắn quan trọng". */
    String VISIBLE = NOT_HIDDEN + NOT_BEFORE_HISTORY_CLEARED;

    /** Đếm THÔ mọi row, kể cả bookmark của tin đang ẩn — dùng để kiểm tra dữ liệu. */
    long countByIdUserId(String userId);

    /** Có row hay không, kể cả khi tin đang ẩn — dùng để kiểm tra dữ liệu. */
    boolean existsByIdUserIdAndIdMessageId(String userId, String messageId);

    @Query("select count(b) from MessageBookmarkEntity b where b.id.userId = :userId" + VISIBLE)
    long countVisibleForUser(@Param("userId") String userId);

    @Query("select case when count(b) > 0 then true else false end from MessageBookmarkEntity b "
            + "where b.id.userId = :userId and b.id.messageId = :messageId" + VISIBLE)
    boolean existsVisible(@Param("userId") String userId, @Param("messageId") String messageId);

    /** Batch lookup: trả danh sách messageId mà user đã bookmark trong tập input. */
    @Query("select b.id.messageId from MessageBookmarkEntity b "
            + "where b.id.userId = :userId and b.id.messageId in :messageIds" + NOT_HIDDEN)
    List<String> findBookmarkedMessageIds(
            @Param("userId") String userId,
            @Param("messageIds") Collection<String> messageIds);

    @Modifying
    @Query("delete from MessageBookmarkEntity b where b.id.userId = :userId and b.id.messageId in :messageIds")
    int deleteAllByUserIdAndMessageIdIn(
            @Param("userId") String userId,
            @Param("messageIds") Collection<String> messageIds);

    /**
     * Gỡ đánh dấu của MỌI người dùng cho toàn bộ tin trong một hội thoại — dùng khi
     * nhóm bị giải tán.
     *
     * <p>Đây là lối duy nhất còn dẫn ngược vào nội dung nhóm sau khi nhóm biến mất
     * (màn "Tin nhắn quan trọng" đọc theo messageId, không đi qua hội thoại), nên
     * xoá hẳn dòng thay vì chỉ dựa vào việc tin đã bị xoá mềm.
     *
     * @return số dòng đánh dấu đã gỡ
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query(value = "delete from message_bookmarks b where b.message_id in "
            + "(select m.id from messages m where m.conversation_id = :conversationId)",
            nativeQuery = true)
    int deleteAllInConversation(@Param("conversationId") String conversationId);

    @Query("select b from MessageBookmarkEntity b where b.id.userId = :userId" + VISIBLE
            + " order by b.bookmarkedAt desc")
    List<MessageBookmarkEntity> findPage(@Param("userId") String userId, Pageable pageable);

    @Query("select b from MessageBookmarkEntity b where b.id.userId = :userId and b.bookmarkedAt < :before"
            + VISIBLE + " order by b.bookmarkedAt desc")
    List<MessageBookmarkEntity> findPageBefore(
            @Param("userId") String userId,
            @Param("before") Instant before,
            Pageable pageable);
}
