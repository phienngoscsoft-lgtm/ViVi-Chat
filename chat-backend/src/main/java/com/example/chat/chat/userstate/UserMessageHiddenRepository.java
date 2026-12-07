package com.example.chat.chat.userstate;

import org.springframework.data.jpa.repository.JpaRepository;

public interface UserMessageHiddenRepository
        extends JpaRepository<UserMessageHiddenEntity, UserMessageHiddenEntity.Key> {

    /** Composite-key derived query: id.userId + id.messageId. */
    boolean existsByIdUserIdAndIdMessageId(String userId, String messageId);

    /** Convenience wrapper giữ tên gọi tự nhiên. */
    default boolean existsByUserIdAndMessageId(String userId, String messageId) {
        return existsByIdUserIdAndIdMessageId(userId, messageId);
    }
}
