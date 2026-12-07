package com.example.chat.chat.room.joinrequest;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.time.Instant;
import java.util.Collection;
import java.util.List;

/**
 * Feature 037 — Truy cập hàng chờ duyệt.
 *
 * <p>Ghi đi qua câu lệnh trả số hàng chứ không qua {@code save}/{@code delete} của
 * JPA: chính con số đó là thứ chặn hai quản trị viên xử lý trùng một yêu cầu
 * (research.md QĐ-7). DELETE của người đến sau phải chờ khoá hàng của người đến
 * trước, xong thấy 0 hàng.
 */
@Repository
public interface RoomJoinRequestRepository
        extends JpaRepository<RoomJoinRequestEntity, RoomJoinRequestEntity.Key> {

    /** Danh sách duyệt — cũ nhất trước (FR-010). */
    List<RoomJoinRequestEntity> findByIdConversationIdOrderByRequestedAtAsc(String conversationId);

    /** Trong {@code userIds}, những người đang có yêu cầu chờ ở nhóm này. */
    @Query("select r.id.userId from RoomJoinRequestEntity r "
            + "where r.id.conversationId = :roomId and r.id.userId in :userIds")
    List<String> findPendingUserIds(@Param("roomId") String roomId,
                                    @Param("userIds") Collection<String> userIds);

    /**
     * Tạo yêu cầu nếu chưa có. Trả 1 khi vừa tạo, 0 khi người đó đã đang chờ —
     * yêu cầu gốc và người đề xuất gốc giữ nguyên (FR-016).
     */
    @Modifying(flushAutomatically = true)
    @Query(value = "INSERT INTO room_join_requests "
            + "(conversation_id, user_id, requested_by, requested_at) "
            + "VALUES (:roomId, :userId, :requestedBy, :requestedAt) "
            + "ON CONFLICT (conversation_id, user_id) DO NOTHING",
            nativeQuery = true)
    int insertIfAbsent(@Param("roomId") String roomId,
                       @Param("userId") String userId,
                       @Param("requestedBy") String requestedBy,
                       @Param("requestedAt") Instant requestedAt);

    /** Xoá một yêu cầu. Trả 0 khi yêu cầu đã được xử lý trước đó. */
    @Modifying(flushAutomatically = true)
    @Query("delete from RoomJoinRequestEntity r "
            + "where r.id.conversationId = :roomId and r.id.userId = :userId")
    int deleteOne(@Param("roomId") String roomId, @Param("userId") String userId);

    /** Dọn cả hàng chờ của một nhóm — dùng khi giải tán. */
    @Modifying(flushAutomatically = true)
    @Query("delete from RoomJoinRequestEntity r where r.id.conversationId = :roomId")
    int deleteAllInConversation(@Param("roomId") String roomId);
}
