package com.example.chat.chat.conversation.preferences;

import java.time.Instant;

/**
 * DTOs cho Feature 013 — pin / mute per-user-per-conversation.
 */
public final class ConversationPreferencesDtos {

    private ConversationPreferencesDtos() {}

    public record PinRequest(boolean pinned) {}

    public record PinResponse(boolean pinned, Instant pinnedAt) {}

    /**
     * {@code durationMinutes}:
     * <ul>
     *   <li>{@code null} — unmute (xoá muted_until)</li>
     *   <li>{@code -1}   — mute vĩnh viễn (muted_until = năm 9999)</li>
     *   <li>{@code >0}   — số phút mute (muted_until = now + minutes)</li>
     * </ul>
     */
    public record MuteRequest(Integer durationMinutes) {}

    public record MuteResponse(Instant mutedUntil) {}

    /** Feature 028 — {@code tagId} tham chiếu {@code user_tags.id}; null = bỏ phân loại. */
    public record TagRequest(String tagId) {}

    public record TagResponse(String tagId) {}

    public record MoveToKhacRequest(boolean movedToKhac) {}

    public record MoveToKhacResponse(boolean movedToKhac) {}

    public record NicknameRequest(String targetUserId, String nickname) {}
}
