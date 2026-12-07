package com.example.chat.chat.conversation;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Optional;

public interface ConversationRepository extends JpaRepository<ConversationEntity, String> {

    Optional<ConversationEntity> findByDmKey(String dmKey);

    /** Đọc hội thoại và KHOÁ dòng tới hết transaction ({@code SELECT … FOR UPDATE}). */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select c from ConversationEntity c where c.id = :id")
    Optional<ConversationEntity> findByIdForUpdate(@Param("id") String id);

    /**
     * Các nhóm còn hoạt động, tên tự sinh, mà {@code userId} là thành viên — tập
     * cần ghép lại tên mỗi khi người này đổi tên hiển thị.
     */
    @Query("select c from ConversationEntity c, ConversationMemberEntity m "
         + "where m.id.conversationId = c.id and m.id.userId = :userId "
         + "and c.nameIsAuto = true and c.deletedAt is null")
    java.util.List<ConversationEntity> findAutoNamedRoomsOfMember(@Param("userId") String userId);

    /**
     * Các nhóm còn hoạt động mà {@code ownerId} đang là trưởng nhóm — tập phải
     * chuyển quyền khi người này bị khoá tài khoản.
     */
    @Query("select c from ConversationEntity c "
         + "where c.ownerId = :ownerId and c.type = 'room' and c.deletedAt is null")
    java.util.List<ConversationEntity> findActiveRoomsOwnedBy(@Param("ownerId") String ownerId);

    /** Feature 014 — idempotency: tìm room đã tạo trước đó theo clientRoomId + creator. */
    @Query("select c from ConversationEntity c "
         + "where c.clientRoomId = :clientRoomId and c.ownerId = :creatorId")
    Optional<ConversationEntity> findByClientRoomIdAndCreator(
            @Param("clientRoomId") String clientRoomId,
            @Param("creatorId") String creatorId);
}
