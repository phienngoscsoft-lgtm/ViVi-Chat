package com.example.chat.chat.room;

import com.example.chat.avatar.AvatarDto;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;

import java.time.Instant;
import java.util.List;

/**
 * Feature 014 — DTOs cho Group Chat.
 * Mọi DTO là record bất biến; Controller trả thẳng record (Jackson tự serialize).
 *
 * <p>Feature 015 — field {@code avatar} thay cho {@code avatarUrl} cũ: trả 4
 * size URL (small/medium/large/xlarge) hoặc {@code null} nếu chưa có avatar.
 */
public final class RoomDtos {
    private RoomDtos() {}

    /** Body cho POST /api/rooms. */
    public record CreateRoomRequest(
            @Size(max = 100, message = "Tên nhóm tối đa 100 ký tự") String name,
            @NotEmpty(message = "Cần ít nhất 1 thành viên ngoài creator")
            @Size(min = 2, max = 99, message = "Nhóm cần 3-100 thành viên (gồm creator)")
            List<String> memberIds,
            @Size(max = 64) String clientRoomId
    ) {}

    /**
     * Body cho PUT /api/rooms/{id} — Feature 014. Avatar nhóm được đổi qua
     * endpoint riêng {@code POST /api/rooms/{id}/avatar} (Feature 015), không
     * còn nhận URL string ở đây.
     */
    public record UpdateRoomRequest(
            @Size(max = 100) String name
    ) {}

    /** Body cho POST /api/rooms/{id}/members. */
    public record AddMembersRequest(
            @NotEmpty @Size(min = 1, max = 99) List<String> memberIds
    ) {}

    /**
     * Feature 037 — Response cho POST /api/rooms/{id}/member-additions.
     *
     * @param added          người đã vào thẳng nhóm
     * @param pendingUserIds người đang chờ duyệt, gồm cả người đã chờ từ trước
     * @param skippedUserIds người không thêm được (bị chặn, tài khoản khoá) — cố
     *                       ý không nêu lý do để thành viên thường không dò ra
     *                       danh sách chặn (FR-017)
     */
    public record AddMembersResultDto(
            List<RoomMemberDto> added,
            List<String> pendingUserIds,
            List<String> skippedUserIds
    ) {}

    /** Body cho PUT /api/rooms/{id}/members/{userId}/role. */
    public record ChangeRoleRequest(String role) {}

    /** Body cho PUT /api/rooms/{id}/transfer-ownership — Feature 014 Option A. */
    public record TransferOwnershipRequest(String newOwnerId) {}

    /** Response cho GET /api/rooms/{id} + POST /api/rooms. */
    public record RoomDto(
            String    id,
            String    name,
            AvatarDto avatar,        // Feature 015 — 4 size URL hoặc null
            int       memberCount,
            String    createdBy,
            Instant   createdAt,
            String    myRole          // "admin" | "member"
    ) {}

    /** Item trong GET /api/rooms/{id}/members. */
    public record RoomMemberDto(
            String    userId,
            String    username,
            String    displayName,
            AvatarDto avatar,         // Feature 015 — avatar user-member, null nếu chưa có
            String    role,
            Instant   joinedAt,
            String    lastReadMessageId,
            Long      lastReadMessageTs,
            /** {@code false} khi tài khoản đã bị admin khoá — client hiện nhãn "Đã khoá". */
            boolean   active
    ) {}

    /** Item trong GET /api/rooms/{id}/blocked-members. */
    public record BlockedMemberDto(
            String    userId,
            String    username,
            String    displayName,
            AvatarDto avatar,
            String    blockedBy,
            String    blockedByName,
            Instant   blockedAt
    ) {}

    /** Body cho POST /api/rooms/{id}/blocked-members. */
    public record BlockMemberRequest(
            @NotEmpty String userId
    ) {}
}


