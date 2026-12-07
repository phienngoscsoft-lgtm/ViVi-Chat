package com.example.chat.chat.room;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.user.User;
import org.springframework.stereotype.Component;

/**
 * Feature 014 — Ánh xạ entity room/user sang DTO cho các service room dùng chung.
 * Tách khỏi service để logic serialize không lẫn với business logic.
 */
@Component
public class RoomDtoMapper {

    private final ConversationMemberRepository memberRepo;
    private final AvatarProperties avatarProps;

    public RoomDtoMapper(ConversationMemberRepository memberRepo,
                         AvatarProperties avatarProps) {
        this.memberRepo = memberRepo;
        this.avatarProps = avatarProps;
    }

    public RoomDtos.RoomDto toDto(ConversationEntity room, String viewerId) {
        var key = new ConversationMemberEntity.Key(room.getId(), viewerId);
        String myRole = memberRepo.findById(key)
                .map(ConversationMemberEntity::getRole)
                .orElse(null);
        int memberCount = memberRepo.findByConversationId(room.getId()).size();
        return new RoomDtos.RoomDto(
                room.getId(),
                room.getName(),
                AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_ROOM,
                        room.getAvatarBaseKey(), room.getAvatarMime(),
                        avatarProps.publicBaseUrl()),
                memberCount,
                room.getOwnerId(),
                room.getCreatedAt(),
                myRole);
    }

    public AvatarDto buildUserAvatar(User user) {
        return AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER,
                user.avatarBaseKey(), user.avatarMime(),
                avatarProps.publicBaseUrl());
    }
}
