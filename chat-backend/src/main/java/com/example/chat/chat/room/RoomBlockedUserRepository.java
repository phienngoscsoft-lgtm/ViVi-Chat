package com.example.chat.chat.room;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.List;

@Repository
public interface RoomBlockedUserRepository extends JpaRepository<RoomBlockedUserEntity, RoomBlockedUserEntity.Key> {

    List<RoomBlockedUserEntity> findByIdConversationId(String conversationId);

    boolean existsByIdConversationIdAndIdUserId(String conversationId, String userId);

    void deleteByIdConversationIdAndIdUserId(String conversationId, String userId);

    void deleteByIdConversationId(String conversationId);
}
