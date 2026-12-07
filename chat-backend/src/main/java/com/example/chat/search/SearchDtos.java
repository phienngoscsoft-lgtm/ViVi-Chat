package com.example.chat.search;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.user.UserSummary;

import java.util.List;

/**
 * Response shape cho global search (Zalo-style). Trả về CHỈ những nhóm liên quan
 * cho scope đang query: scope=all → contacts + groups + messages; scope=messages → messages.
 *
 * <p>Trường rỗng vẫn xuất hiện trong JSON (list rỗng) để client không phải null-check.
 */
public final class SearchDtos {
    private SearchDtos() {}

    public record GroupHit(
            String id,
            String name,
            AvatarDto avatar,
            int memberCount
    ) {}

    public record MessageHit(
            String messageId,
            String conversationId,
            UserSummary peer,
            String senderId,
            String senderDisplayName,
            boolean senderIsMe,
            String snippet,
            long ts
    ) {}

    public record SearchResponse(
            String query,
            List<UserSummary> contacts,
            List<GroupHit> groups,
            List<MessageHit> messages
    ) {
        public SearchResponse(String query, List<UserSummary> contacts, List<MessageHit> messages) {
            this(query, contacts, List.of(), messages);
        }
    }
}

