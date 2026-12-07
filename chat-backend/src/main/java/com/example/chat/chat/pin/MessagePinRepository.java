package com.example.chat.chat.pin;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;

public interface MessagePinRepository extends JpaRepository<MessagePinEntity, String> {

    /** List pins của một conversation, mới ghim trước. */
    List<MessagePinEntity> findByConversationIdOrderByPinnedAtDesc(String conversationId);

    /** Gỡ mọi ghim của một hội thoại — dùng khi nhóm bị giải tán. */
    int deleteByConversationId(String conversationId);
}
