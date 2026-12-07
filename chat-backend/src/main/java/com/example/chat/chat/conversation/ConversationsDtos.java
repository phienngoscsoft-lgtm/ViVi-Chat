package com.example.chat.chat.conversation;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.user.UserSummary;

import java.time.Instant;
import java.util.List;

public final class ConversationsDtos {
    private ConversationsDtos() {}

    /**
     * Tin cuối để dựng dòng preview trong danh sách hội thoại.
     *
     * <p>{@code recalled} bắt buộc phải có: tin đã thu hồi bị wipe {@code text}
     * nhưng vẫn giữ {@code contentType} gốc, nên nếu chỉ nhìn hai field đó thì
     * client sẽ dựng nhãn "[Hình ảnh]" cho một tin không còn nội dung.
     */
    public record LastMessagePreview(
            String id,
            String text,
            String contentType,
            long ts,
            boolean senderIsMe,
            boolean recalled
    ) {}

    /**
     * Feature 013 — bổ sung {@code isPinned} (true khi viewer ghim) và
     * {@code mutedUntil} (null = không mute).
     *
     * <p>Feature 014 — bổ sung 5 field optional cho ROOM: {@code type} =
     * "dm"|"room"; {@code name}/{@code memberCount} ROOM only;
     * {@code lastMessageSenderDisplayName} tên người gửi tin cuối.
     *
     * <p>Feature 015 — field {@code avatar} thay cho {@code avatarUrl}: DM
     * lấy avatar của peer; ROOM lấy avatar nhóm; null nếu chưa có avatar.
     */
    public record ConversationSummary(
            String conversationId,
            String type,
            UserSummary peer,
            String name,
            AvatarDto avatar,
            Integer memberCount,
            String lastMessageSenderDisplayName,
            LastMessagePreview lastMessage,
            boolean isPinned,
            Instant mutedUntil,
            Integer unreadCount,
            String assignedTagId,
            boolean isMovedToKhac
    ) {}

    public record ConversationsListResponse(List<ConversationSummary> items) {}
}
