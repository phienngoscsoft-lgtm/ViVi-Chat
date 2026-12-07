package com.example.chat.chat.bookmark;

import com.example.chat.chat.dm.DmDtos;

import java.util.List;

public final class BookmarkDtos {
    private BookmarkDtos() {}

    public record SetBookmarkRequest(boolean bookmarked) {}

    public record BookmarkState(String messageId, boolean bookmarked, Long bookmarkedAt) {}

    /** Một entry trong màn "Tin nhắn quan trọng". */
    public record BookmarkEntryDto(
            DmDtos.MessagePayload message,
            OriginDmInfo originDm,
            long bookmarkedAt,
            PeerInfo sender
    ) {}

    /** Thông tin DM gốc của bookmark — peer + conversationId để navigate. */
    public record OriginDmInfo(String conversationId, PeerInfo peer) {}

    public record PeerInfo(String id, String username, String displayName, com.example.chat.avatar.AvatarDto avatar) {}

    public record BookmarkListResponse(
            List<BookmarkEntryDto> items,
            Long nextBefore,
            boolean hasMore
    ) {}
}
