package com.example.chat.search;

import com.example.chat.chat.conversation.ConversationEntity;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface GroupSearchRepository extends Repository<ConversationEntity, String> {

    @Query(value = """
            select
                c.id                                              as "id",
                c.name                                            as "name",
                c.avatar_base_key                              as "avatarBaseKey",
                c.avatar_mime                                  as "avatarMime",
                (select count(*)::int from conversation_members cm where cm.conversation_id = c.id)
                                                                  as "memberCount"
            from conversations c
            join conversation_members me
                on me.conversation_id = c.id and me.user_id = :viewerId
            where c.type = 'room'
              and c.deleted_at is null
              and search_normalize(c.name) like search_normalize(cast(:namePattern as text)) escape '!'
            order by c.name asc
            """, nativeQuery = true)
    List<GroupHitRow> search(
            @Param("viewerId") String viewerId,
            @Param("namePattern") String namePattern,
            Pageable pageable);
}
