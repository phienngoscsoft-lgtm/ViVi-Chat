package com.example.chat.chat.mydocuments;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface MyDocumentsItemRepository extends JpaRepository<MyDocumentsItemEntity, String> {

    /**
     * FR-001 → FR-004 — Dung lượng đã dùng của một kho.
     *
     * <p>{@code DISTINCT ON (attachment_id)} là bắt buộc chứ không phải tối ưu:
     * cùng một file lưu hai lần chỉ tốn dung lượng một lần (FR-002). Chỉ cộng
     * diện PERMANENT — nội dung lưu tạm không tính (FR-003).
     */
    @Query(value = """
            SELECT COALESCE(SUM(size_bytes), 0)
            FROM (
                SELECT DISTINCT ON (attachment_id) attachment_id, size_bytes
                FROM my_document_items
                WHERE owner_id = :ownerId AND storage_class = 'PERMANENT'
            ) AS unique_files
            """, nativeQuery = true)
    long sumPermanentBytes(@Param("ownerId") String ownerId);

    /** FR-005 — Phân rã theo loại; tổng các nhóm bằng đúng {@link #sumPermanentBytes}. */
    @Query(value = """
            SELECT kind, SUM(size_bytes) AS bytes, COUNT(*) AS item_count
            FROM (
                SELECT DISTINCT ON (attachment_id) attachment_id, kind, size_bytes
                FROM my_document_items
                WHERE owner_id = :ownerId AND storage_class = 'PERMANENT'
            ) AS unique_files
            GROUP BY kind
            """, nativeQuery = true)
    List<Object[]> sumPermanentBytesByKind(@Param("ownerId") String ownerId);

    /** Tóm tắt nội dung lưu tạm: số mục, tổng dung lượng, mốc hết hạn sớm nhất. */
    @Query(value = """
            SELECT COUNT(*) AS item_count,
                   COALESCE(SUM(size_bytes), 0) AS bytes,
                   MIN(expires_at) AS next_expiry
            FROM my_document_items
            WHERE owner_id = :ownerId AND storage_class = 'TEMPORARY'
            """, nativeQuery = true)
    List<Object[]> summarizeTemporary(@Param("ownerId") String ownerId);

    /**
     * FR-018 — Một trang màn dọn dẹp, nặng nhất lên đầu.
     *
     * <p>Con trỏ là cặp {@code (size_bytes, message_id)} chứ không phải một cột
     * đơn: nhiều mục cùng kích thước là chuyện thường, và cột đơn sẽ làm trang
     * sau lặp hoặc bỏ sót chúng. Trang đầu truyền {@code cursorMessageId = null}.
     *
     * <p>{@code CAST(... AS text)} quanh tham số nullable vì Postgres không suy
     * được kiểu của một tham số null trần trong biểu thức so sánh.
     */
    @Query(value = """
            SELECT * FROM my_document_items
            WHERE owner_id = :ownerId
              AND (CAST(:kind AS text) IS NULL OR kind = CAST(:kind AS text))
              AND (CAST(:storageClass AS text) IS NULL OR storage_class = CAST(:storageClass AS text))
              AND (CAST(:cursorMessageId AS text) IS NULL
                   OR (size_bytes, message_id) < (:cursorSize, CAST(:cursorMessageId AS text)))
            ORDER BY size_bytes DESC, message_id DESC
            LIMIT :limit
            """, nativeQuery = true)
    List<MyDocumentsItemEntity> findPageBySizeDesc(@Param("ownerId") String ownerId,
                                                   @Param("kind") String kind,
                                                   @Param("storageClass") String storageClass,
                                                   @Param("cursorSize") Long cursorSize,
                                                   @Param("cursorMessageId") String cursorMessageId,
                                                   @Param("limit") int limit);

    /** FR-018 — Cùng bộ lọc, sắp theo thời điểm đưa vào kho, mới nhất lên đầu. */
    @Query(value = """
            SELECT * FROM my_document_items
            WHERE owner_id = :ownerId
              AND (CAST(:kind AS text) IS NULL OR kind = CAST(:kind AS text))
              AND (CAST(:storageClass AS text) IS NULL OR storage_class = CAST(:storageClass AS text))
              AND (CAST(:cursorMessageId AS text) IS NULL
                   OR (created_at, message_id) < (CAST(:cursorCreatedAt AS timestamptz), CAST(:cursorMessageId AS text)))
            ORDER BY created_at DESC, message_id DESC
            LIMIT :limit
            """, nativeQuery = true)
    List<MyDocumentsItemEntity> findPageByNewest(@Param("ownerId") String ownerId,
                                                 @Param("kind") String kind,
                                                 @Param("storageClass") String storageClass,
                                                 @Param("cursorCreatedAt") Instant cursorCreatedAt,
                                                 @Param("cursorMessageId") String cursorMessageId,
                                                 @Param("limit") int limit);

    /** FR-014 — Mục lưu tạm đã quá hạn, cho {@code MyDocumentsExpiryJob}. */
    List<MyDocumentsItemEntity> findAllByStorageClassAndExpiresAtBefore(
            MyDocumentsItemEntity.StorageClass storageClass, Instant before);

    /**
     * Dòng mồ côi: tin nhắn tương ứng không còn tồn tại. Có thật vì bảng này
     * không có FK tới {@code messages} (bảng phân mảnh) — xem đầu V52.
     */
    @Query(value = """
            SELECT i.* FROM my_document_items i
            WHERE NOT EXISTS (SELECT 1 FROM messages m WHERE m.id = i.message_id)
            LIMIT :limit
            """, nativeQuery = true)
    List<MyDocumentsItemEntity> findOrphans(@Param("limit") int limit);

    List<MyDocumentsItemEntity> findAllByOwnerIdAndMessageIdIn(String ownerId, List<String> messageIds);
}
