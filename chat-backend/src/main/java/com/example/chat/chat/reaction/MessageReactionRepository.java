package com.example.chat.chat.reaction;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.Collection;
import java.util.List;

public interface MessageReactionRepository
        extends JpaRepository<MessageReactionEntity, MessageReactionEntity.Key> {

    @Query("""
        select r from MessageReactionEntity r
        where r.id.messageId in :messageIds
        order by r.createdAt asc
        """)
    List<MessageReactionEntity> findByMessageIds(@Param("messageIds") Collection<String> messageIds);

    /** Feature 003 — cascade xoá khi recall (FR-013). */
    @org.springframework.data.jpa.repository.Modifying
    @Query("delete from MessageReactionEntity r where r.id.messageId = :messageId")
    int deleteAllByMessageId(@Param("messageId") String messageId);
}
