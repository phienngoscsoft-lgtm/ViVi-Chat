package com.example.chat.chat.conversation.info;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.user.UserSummary;

import java.time.Instant;
import java.util.List;

/**
 * DTOs cho Feature 013 — Panel "Thông tin hội thoại".
 * Feature 014 mở rộng cho ROOM: thêm name/avatar/memberCount/myRole/topMembers.
 * Tất cả là record để serialize JSON tự nhiên.
 */
public final class ConversationInfoDtos {

    private ConversationInfoDtos() {}

    /**
     * Hồ sơ peer rút gọn cho header panel.
     * online + lastSeenAt là best-effort — null/false nếu hệ thống chưa có
     * presence (xem A5 trong spec).
     */
    public record PeerDto(
            String id,
            String username,
            String displayName,
            AvatarDto avatar,
            Instant lastSeenAt,
            boolean online,
            String lastReadMessageId,
            Long lastReadMessageTs,
            /** {@code false} khi tài khoản đã bị admin khoá — client vô hiệu ô soạn tin. */
            boolean active
    ) {}

    /**
     * Feature 014 — Thành viên trong room snapshot cho info panel.
     * Hiển thị ở section "Thành viên nhóm" và bộ lọc "Người gửi" của panel tìm kiếm.
     */
    public record RoomMemberDto(
            String userId,
            String username,
            String displayName,
            AvatarDto avatar,
            String role,                // "admin" | "member"
            Instant joinedAt,
            String lastReadMessageId,
            Long lastReadMessageTs,
            /** {@code false} khi tài khoản đã bị admin khoá — client hiện nhãn "Đã khoá". */
            boolean active
    ) {}

    /**
     * Response của {@code GET /api/conversations/{id}/info} và
     * {@code GET /api/chat/dm/{peerId}/info}.
     *
     * <ul>
     *   <li><b>DM</b>: {@code peer} non-null; 5 field ROOM null.</li>
     *   <li><b>ROOM</b>: {@code name}/{@code memberCount}/{@code myRole}/
     *       {@code topMembers} non-null; {@code peer} null.</li>
     * </ul>
     */
    public record ConversationInfoDto(
            String conversationId,
            String type,                // "dm" | "room"
            PeerDto peer,               // null nếu room
            // Feature 014 — ROOM specific fields:
            String name,                // tên nhóm; null cho DM
            AvatarDto avatar,           // avatar nhóm
            Integer memberCount,        // số thành viên; null cho DM
            String myRole,              // "admin"|"member" của caller; null cho DM
            String createdBy,           // userId của người tạo nhóm = "Trưởng nhóm"; null cho DM
            boolean amIOwner,           // true nếu caller là Trưởng nhóm; false cho DM hoặc non-owner ROOM
            List<RoomMemberDto> topMembers,  // MỌI thành viên (admin trước, joinedAt ASC); null cho DM. Tên giữ vì app cũ đọc field này
            // Common fields:
            boolean isPinned,
            Instant pinnedAt,
            Instant mutedUntil,
            long mediaCount,
            long fileCount,
            long linkCount
    ) {}
}
