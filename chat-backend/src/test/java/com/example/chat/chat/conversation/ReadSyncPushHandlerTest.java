package com.example.chat.chat.conversation;

import com.example.chat.notification.PushNotificationService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("ReadSyncPushHandler — silent push đồng bộ trạng thái đã đọc (RT-01)")
class ReadSyncPushHandlerTest {

    private static final String VIEWER_ID = "u_viewer";
    private static final String PEER_ID = "u_peer";
    private static final String DM_CONVERSATION_ID = "c_dm";
    private static final String ROOM_CONVERSATION_ID = "c_room";

    private PushNotificationService pushNotificationService;
    private ConversationRepository conversationRepository;
    private ReadSyncPushHandler handler;

    @BeforeEach
    void setUp() {
        pushNotificationService = mock(PushNotificationService.class);
        conversationRepository = mock(ConversationRepository.class);
        handler = new ReadSyncPushHandler(pushNotificationService, conversationRepository);
    }

    private void givenDmConversation() {
        // dm_key sắp xếp 2 id theo thứ tự từ điển (xem ChannelNames.dmKey)
        var dm = new ConversationEntity(DM_CONVERSATION_ID, ConversationEntity.TYPE_DM,
                PEER_ID + "_" + VIEWER_ID, null, VIEWER_ID, Instant.now());
        when(conversationRepository.findById(DM_CONVERSATION_ID)).thenReturn(Optional.of(dm));
    }

    private void givenRoomConversation() {
        var room = new ConversationEntity(ROOM_CONVERSATION_ID, ConversationEntity.TYPE_ROOM,
                null, "Nhóm dự án", VIEWER_ID, Instant.now());
        when(conversationRepository.findById(ROOM_CONVERSATION_ID)).thenReturn(Optional.of(room));
    }

    private Map<String, String> captureSentData() {
        ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
        verify(pushNotificationService, times(1)).sendReadSyncPush(eq(VIEWER_ID), dataCaptor.capture());
        return dataCaptor.getValue();
    }

    @Test
    @DisplayName("Nhận cả 'message.read' và 'read_all_sync'")
    void supportsBothReadEvents() {
        assertThat(handler.supports("message.read")).isTrue();
        assertThat(handler.supports("read_all_sync")).isTrue();
        assertThat(handler.supports("message")).isFalse();
    }

    @Nested
    @DisplayName("message.read — dời mốc đọc của một hội thoại")
    class MessageRead {

        @Test
        @DisplayName("Gửi silent push cho chính người đọc với data.type=read và mốc tin đã đọc")
        void sendsSilentReadPushToViewer() {
            // given
            givenDmConversation();

            // when
            handler.handle("chat:dm:" + PEER_ID + "_" + VIEWER_ID, Map.of(
                    "type", "message.read",
                    "conversationId", DM_CONVERSATION_ID,
                    "userId", VIEWER_ID,
                    "lastReadMessageId", "m_last"));

            // then
            Map<String, String> data = captureSentData();
            assertThat(data.get("type")).isEqualTo("read");
            assertThat(data.get("lastReadMessageId")).isEqualTo("m_last");
            assertThat(data.get("conversationId")).isEqualTo(DM_CONVERSATION_ID);
        }

        @Test
        @DisplayName("Hội thoại DM → chatId là id người đối diện (khớp push tin nhắn, để gỡ đúng thông báo)")
        void dmConversation_chatIdIsPeerId() {
            // given
            givenDmConversation();

            // when
            handler.handle("chat:dm:" + PEER_ID + "_" + VIEWER_ID, Map.of(
                    "type", "message.read",
                    "conversationId", DM_CONVERSATION_ID,
                    "userId", VIEWER_ID));

            // then — KHÔNG phải conversationId: MessagePushHandler vẽ thông báo DM theo id người gửi
            assertThat(captureSentData().get("chatId"))
                    .as("chatId của DM phải là peer id để lệnh gỡ thông báo trúng đúng id đã vẽ")
                    .isEqualTo(PEER_ID);
        }

        @Test
        @DisplayName("Hội thoại nhóm → chatId là conversationId")
        void roomConversation_chatIdIsConversationId() {
            // given
            givenRoomConversation();

            // when
            handler.handle("chat:room:" + ROOM_CONVERSATION_ID, Map.of(
                    "type", "message.read",
                    "conversationId", ROOM_CONVERSATION_ID,
                    "userId", VIEWER_ID));

            // then
            assertThat(captureSentData().get("chatId")).isEqualTo(ROOM_CONVERSATION_ID);
        }

        @Test
        @DisplayName("Không tra được hội thoại → vẫn gửi push, chatId lùi về conversationId")
        void unknownConversation_fallsBackToConversationId() {
            // given — hội thoại đã bị xoá giữa lúc event nằm trong outbox
            when(conversationRepository.findById("c_bien_mat")).thenReturn(Optional.empty());

            // when
            handler.handle("chat:room:c_bien_mat", Map.of(
                    "type", "message.read",
                    "conversationId", "c_bien_mat",
                    "userId", VIEWER_ID));

            // then
            assertThat(captureSentData().get("chatId")).isEqualTo("c_bien_mat");
        }

        @Test
        @DisplayName("Thiếu conversationId → không gửi push")
        void missingConversation_noPush() {
            handler.handle("chat:dm:u1_u2", Map.of("type", "message.read", "userId", VIEWER_ID));

            verify(pushNotificationService, never()).sendReadSyncPush(any(), any());
        }
    }

    @Test
    @DisplayName("read_all_sync → silent push 'đã đọc tất cả' cho viewer (reset badge), data.type=read_all")
    void readAllSync_sendsReadAllPush() {
        handler.handle("system:" + VIEWER_ID, Map.of("type", "read_all_sync", "userId", VIEWER_ID));

        assertThat(captureSentData().get("type")).isEqualTo("read_all");
    }
}
