package com.example.chat.chat.note;

import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;
import java.util.List;

@Repository
public interface NoteRepository extends JpaRepository<NoteEntity, String> {

    /**
     * Ghi chú của một hội thoại cho Bảng tin hội thoại: đã ghim lên đầu, phần
     * còn lại mới nhất trước.
     */
    List<NoteEntity> findByConversationIdOrderByPinnedDescCreatedAtDesc(
            String conversationId, Limit limit);
}
