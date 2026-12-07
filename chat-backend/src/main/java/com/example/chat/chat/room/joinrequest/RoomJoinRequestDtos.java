package com.example.chat.chat.room.joinrequest;

import com.example.chat.avatar.AvatarDto;

import java.time.Instant;

/**
 * Feature 037 — DTO cho {@code /api/rooms/{id}/join-requests}.
 * Tham chiếu: specs/037-room-join-approval/contracts/room-join-requests-api.yaml.
 */
public final class RoomJoinRequestDtos {

    private RoomJoinRequestDtos() {}

    /** Một yêu cầu đang chờ duyệt. */
    public record JoinRequestDto(
            String userId,
            String username,
            String displayName,
            AvatarDto avatar,
            /** {@code false} khi tài khoản đã bị khoá — chỉ còn từ chối được (FR-020). */
            boolean accountActive,
            /** Null khi tài khoản người đề xuất đã bị xoá hẳn. */
            String requestedById,
            String requestedByName,
            Instant requestedAt) {}
}
