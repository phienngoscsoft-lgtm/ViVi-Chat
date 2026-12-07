package com.example.chat.chat.attachment;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface AttachmentRepository extends JpaRepository<AttachmentEntity, String> {

    /**
     * Đọc tệp của người tải lên và KHOÁ dòng tới hết transaction gửi tin
     * ({@code SELECT … FOR UPDATE}) — cặp với {@link #findForUpdateById} của
     * {@code AttachmentGcJob}: hai bên xếp hàng trên cùng dòng, nên job không thể xoá
     * object của một tệp vừa được gắn vào tin (rà soát DB 2026-09-26).
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    Optional<AttachmentEntity> findForUpdateByIdAndUploaderId(String id, String uploaderId);

    /** Khoá dòng tệp — {@code AttachmentGcJob} kiểm lại "còn mồ côi" dưới khoá rồi mới xoá. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    Optional<AttachmentEntity> findForUpdateById(String id);

    Optional<AttachmentEntity> findByObjectKey(String objectKey);

    /** Quét file mồ côi: PENDING quá hạn — phục vụ {@code AttachmentGcJob}. */
    List<AttachmentEntity> findAllByStatusAndCreatedAtBefore(
            AttachmentEntity.Status status, Instant before);

    /**
     * Tin nhắn SỐNG (không recall, không xoá, không bị chính user ẩn, không nằm
     * trong phần lịch sử user đã xoá phía mình) tham chiếu attachment, nằm trong
     * hội thoại mà user là thành viên hiện tại — điều kiện gốc của
     * FR-002/FR-005/FR-006. Ghép vào hai truy vấn bên dưới để luật này chỉ tồn tại
     * một bản. Mốc tham gia của Feature 029 KHÔNG nằm ở đây mà tính ở Java
     * ({@code RoomHistoryVisibility}), vì nó phụ thuộc cài đặt từng nhóm.
     */
    String LIVE_REFERENCES_VISIBLE_TO_MEMBER = """
            FROM messages m
            JOIN conversation_members cm
              ON cm.conversation_id = m.conversation_id AND cm.user_id = :userId
            LEFT JOIN user_message_hidden h
              ON h.message_id = m.id AND h.user_id = :userId
            WHERE m.metadata ->> 'attachment_id' = :attachmentId
              AND m.recalled_at IS NULL
              AND m.deleted_at IS NULL
              AND h.message_id IS NULL
              AND (cm.history_cleared_at IS NULL OR m.created_at > cm.history_cleared_at)
            """;

    /** Các hội thoại chứa ít nhất một tin sống tham chiếu attachment mà user là thành viên. */
    @Query(value = "SELECT DISTINCT m.conversation_id " + LIVE_REFERENCES_VISIBLE_TO_MEMBER,
            nativeQuery = true)
    List<String> findConversationIdsWithLiveReference(@Param("attachmentId") String attachmentId,
                                                      @Param("userId") String userId);

    /**
     * Feature 029 FR-018 — Trong {@code conversationId}, còn tin sống nào tham chiếu
     * attachment được tạo SAU {@code visibleFrom} (mốc tham gia của người xem) không.
     */
    @Query(value = "SELECT EXISTS (SELECT 1 " + LIVE_REFERENCES_VISIBLE_TO_MEMBER + """
              AND m.conversation_id = :conversationId
              AND m.created_at > :visibleFrom
            )""", nativeQuery = true)
    boolean existsLiveReferenceCreatedAfter(@Param("attachmentId") String attachmentId,
                                            @Param("userId") String userId,
                                            @Param("conversationId") String conversationId,
                                            @Param("visibleFrom") Instant visibleFrom);

    /**
     * FR-010 — Đếm tin nhắn còn tham chiếu attachment, loại trừ tin đang bị
     * purge. Tính cả tin soft-deleted chưa purge (object phải giữ đến khi tin
     * cuối cùng bị xoá cứng).
     */
    @Query(value = """
            SELECT count(*)
            FROM messages m
            WHERE m.metadata ->> 'attachment_id' = :attachmentId
              AND m.id <> :excludeMessageId
            """, nativeQuery = true)
    long countMessagesReferencingExcluding(@Param("attachmentId") String attachmentId,
                                           @Param("excludeMessageId") String excludeMessageId);
}
