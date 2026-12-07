package com.example.chat.user;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.UserNicknameEntity;
import com.example.chat.chat.conversation.UserNicknameRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.room.RoomAutoNameService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import reactor.core.publisher.Mono;

import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.*;

@DisplayName("DisplayNameChangePropagator — lan tin khi một người đổi tên hiển thị")
class DisplayNameChangePropagatorTest {

    private static final String RENAMER_ID = "u1";
    private static final String NEW_DISPLAY_NAME = "Phiên NV";

    private CentrifugoClient centrifugo;
    private ConversationMemberRepository memberRepo;
    private UserNicknameRepository nicknameRepo;
    private MessageRepository messageRepo;
    private RoomAutoNameService autoNameService;
    private DisplayNameChangePropagator propagator;

    @BeforeEach
    void setUp() {
        centrifugo = mock(CentrifugoClient.class);
        memberRepo = mock(ConversationMemberRepository.class);
        nicknameRepo = mock(UserNicknameRepository.class);
        messageRepo = mock(MessageRepository.class);
        autoNameService = mock(RoomAutoNameService.class);

        when(centrifugo.publish(anyString(), any())).thenReturn(Mono.just(Map.of()));
        when(memberRepo.findPeerUserIds(RENAMER_ID)).thenReturn(List.of(RENAMER_ID, "u2"));
        when(nicknameRepo.findByIdTargetId(RENAMER_ID)).thenReturn(List.of());
        when(autoNameService.autoNamedRoomsOf(RENAMER_ID)).thenReturn(List.of());

        propagator = new DisplayNameChangePropagator(
                centrifugo, memberRepo, nicknameRepo, messageRepo, autoNameService);
    }

    /** Payload gửi vào kênh cá nhân của một người nhận cụ thể. */
    @SuppressWarnings("unchecked")
    private Map<String, Object> payloadSentTo(String receiverId) {
        var captor = ArgumentCaptor.forClass(Object.class);
        verify(centrifugo, atLeastOnce()).publish(eq("system:" + receiverId), captor.capture());
        return (Map<String, Object>) captor.getValue();
    }

    @Nested
    @DisplayName("Phát sự kiện profile.updated")
    class PublishProfileUpdated {

        @Test
        @DisplayName("Gửi tới mọi người có hội thoại chung, kể cả chính người đổi tên (đa thiết bị)")
        void shouldPublishToEveryPeerAndSelf_whenDisplayNameChanged() {
            propagator.propagate(RENAMER_ID, NEW_DISPLAY_NAME);

            assertThat(payloadSentTo("u2"))
                    .as("người có hội thoại chung phải nhận được tên mới")
                    .containsEntry("type", "profile.updated")
                    .containsEntry("id", RENAMER_ID)
                    .containsEntry("displayName", NEW_DISPLAY_NAME);
            assertThat(payloadSentTo(RENAMER_ID))
                    .as("chính chủ cũng nhận, để các thiết bị khác cùng cập nhật")
                    .containsEntry("displayName", NEW_DISPLAY_NAME);
        }

        @Test
        @DisplayName("Người đã đặt biệt danh cho người đổi tên → nhận lại BIỆT DANH, không phải tên mới")
        void shouldSendNickname_whenReceiverHasNicknameForRenamer() {
            // given — u2 gọi u1 là "Sếp"
            when(nicknameRepo.findByIdTargetId(RENAMER_ID))
                    .thenReturn(List.of(new UserNicknameEntity("u2", RENAMER_ID, "Sếp")));

            // when
            propagator.propagate(RENAMER_ID, NEW_DISPLAY_NAME);

            // then — tên mới không được đè lên biệt danh mà u2 tự đặt
            assertThat(payloadSentTo("u2")).containsEntry("displayName", "Sếp");
            assertThat(payloadSentTo(RENAMER_ID)).containsEntry("displayName", NEW_DISPLAY_NAME);
        }

        @Test
        @DisplayName("Người dùng chưa có hội thoại nào → vẫn nhận sự kiện của chính mình")
        void shouldPublishToSelf_whenUserHasNoConversation() {
            when(memberRepo.findPeerUserIds(RENAMER_ID)).thenReturn(List.of());

            propagator.propagate(RENAMER_ID, NEW_DISPLAY_NAME);

            assertThat(payloadSentTo(RENAMER_ID)).containsEntry("id", RENAMER_ID);
        }
    }

    @Nested
    @DisplayName("Làm mới các bản sao của tên")
    class RefreshDenormalizedCopies {

        @Test
        @DisplayName("Trích dẫn trong tin trả lời cũ được cập nhật sang tên mới")
        void shouldRefreshReplySenderName_whenDisplayNameChanged() {
            propagator.propagate(RENAMER_ID, NEW_DISPLAY_NAME);

            verify(messageRepo).refreshReplySenderName(RENAMER_ID, NEW_DISPLAY_NAME);
        }

        @Test
        @DisplayName("Nhóm chưa đặt tên được ghép lại tên và báo cho cả nhóm qua room.updated")
        void shouldRecomputeAndAnnounce_whenRoomNameIsAuto() {
            // given — u1 là thành viên của nhóm r1 chưa đặt tên
            var room = new ConversationEntity(
                    "r1", ConversationEntity.TYPE_ROOM, null, "Tên cũ, B", "u1", null);
            room.setNameIsAuto(true);
            when(autoNameService.autoNamedRoomsOf(RENAMER_ID)).thenReturn(List.of(room));
            when(autoNameService.recompute(room)).thenReturn("Phiên NV, B");

            // when
            propagator.propagate(RENAMER_ID, NEW_DISPLAY_NAME);

            // then
            var captor = ArgumentCaptor.forClass(Object.class);
            verify(centrifugo).publish(eq("chat:room:r1"), captor.capture());
            @SuppressWarnings("unchecked")
            var payload = (Map<String, Object>) captor.getValue();
            assertThat(payload)
                    .containsEntry("type", "room.updated")
                    .containsEntry("roomId", "r1")
                    .containsEntry("name", "Phiên NV, B");
        }

        @Test
        @DisplayName("Tên nhóm ghép lại không đổi → không phát room.updated thừa")
        void shouldNotAnnounce_whenRecomputedNameUnchanged() {
            var room = new ConversationEntity(
                    "r1", ConversationEntity.TYPE_ROOM, null, "Tên cũ", "u1", null);
            room.setNameIsAuto(true);
            when(autoNameService.autoNamedRoomsOf(RENAMER_ID)).thenReturn(List.of(room));
            when(autoNameService.recompute(room)).thenReturn(null);

            propagator.propagate(RENAMER_ID, NEW_DISPLAY_NAME);

            verify(centrifugo, never()).publish(eq("chat:room:r1"), any());
        }
    }
}
