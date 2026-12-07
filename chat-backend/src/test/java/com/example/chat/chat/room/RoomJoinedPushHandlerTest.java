package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("RoomJoinedPushHandler — push 'bạn được thêm vào nhóm'")
class RoomJoinedPushHandlerTest {

    private PushNotificationService pushNotificationService;
    private ConversationRepository conversationRepo;
    private UserRepository userRepo;
    private RoomJoinedPushHandler handler;

    @BeforeEach
    void setUp() {
        pushNotificationService = mock(PushNotificationService.class);
        conversationRepo = mock(ConversationRepository.class);
        userRepo = mock(UserRepository.class);
        handler = new RoomJoinedPushHandler(pushNotificationService, conversationRepo, userRepo);
    }

    private ConversationEntity room(String name, String createdBy) {
        var room = mock(ConversationEntity.class);
        when(room.getName()).thenReturn(name);
        when(room.getOwnerId()).thenReturn(createdBy);
        return room;
    }

    @Test
    @DisplayName("Chỉ nhận eventType 'room.joined'")
    void supportsOnlyRoomJoined() {
        assertThat(handler.supports("room.joined")).isTrue();
        assertThat(handler.supports("message")).isFalse();
    }

    @Test
    @DisplayName("Thành viên mới (khác người tạo) → nhận push với tên nhóm + tên người tạo")
    void newMember_receivesPush() {
        // given — nhóm r1 do u1 tạo, thêm u2 vào
        var room = room("Team Dev", "u1");
        when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
        when(userRepo.findById("u1"))
                .thenReturn(Optional.of(new User("u1", "alice", "h", "Alice", Instant.now(), null, null)));

        // when — kênh system:<recipient>
        handler.handle("system:u2", Map.of("type", "room.joined", "roomId", "r1"));

        // then
        verify(pushNotificationService, times(1)).sendPushNotification(
                eq("u2"), eq(PushNotificationService.GROUP_TITLE_BADGE + "Team Dev"),
                eq("Alice đã thêm bạn vào nhóm"), any());
    }

    @Test
    @DisplayName("Người nhận chính là người tạo nhóm → không gửi push")
    void creator_noPush() {
        var room = room("Team", "u1");
        when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));

        handler.handle("system:u1", Map.of("type", "room.joined", "roomId", "r1"));

        verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
    }

    @Test
    @DisplayName("Nhóm không tồn tại → không gửi push")
    void roomNotFound_noPush() {
        when(conversationRepo.findById("r_missing")).thenReturn(Optional.empty());

        handler.handle("system:u2", Map.of("type", "room.joined", "roomId", "r_missing"));

        verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
    }
}
