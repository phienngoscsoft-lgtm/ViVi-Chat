package com.example.chat.notification;

import com.example.chat.chat.message.MessagePushHandler;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.mockito.junit.jupiter.MockitoSettings;
import org.mockito.quality.Strictness;

import java.util.Map;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verifyNoInteractions;

/**
 * Feature 031 (FR-027, SC-008) — Kho cá nhân im lặng.
 *
 * <p>Đợt 1 đã chặn push cho tin nhắn trong kho; đợt 2 thêm ba loại sự kiện mới
 * trên cùng kênh ({@code documents.items_removed}, {@code documents.item_kept}).
 * Test này khoá lại: không sự kiện nào của kho chạm tới đường push.
 */
@ExtendWith(MockitoExtension.class)
@MockitoSettings(strictness = Strictness.LENIENT)
class MyDocumentsNoPushIT {

    private static final String STORE_CHANNEL = "chat:self:u_alice";

    @Mock private PushNotificationService pushNotificationService;
    @Mock private com.example.chat.user.UserRepository userRepo;
    @Mock private com.example.chat.chat.conversation.ConversationRepository conversationRepo;
    @Mock private com.example.chat.chat.conversation.ConversationMemberRepository memberRepo;

    @InjectMocks private MessagePushHandler pushHandler;

    @Nested
    @DisplayName("Sự kiện của kho cá nhân không sinh thông báo đẩy")
    class StoreEventsAreSilent {

        @Test
        // FR-027: xoá trong màn dọn dẹp không đẩy thông báo
        @DisplayName("documents.items_removed trên kênh kho → không gọi push")
        void itemsRemovedEvent_doesNotPush() {
            pushHandler.handle(STORE_CHANNEL, Map.of(
                    "type", "documents.items_removed",
                    "messageIds", java.util.List.of("m_1", "m_2"),
                    "reason", "manual"));

            verifyNoInteractions(pushNotificationService);
        }

        @Test
        // FR-027: job dọn hết hạn chạy lúc 3 giờ sáng — càng không được đánh thức ai
        @DisplayName("documents.items_removed do hết hạn → không gọi push")
        void expiredEvent_doesNotPush() {
            pushHandler.handle(STORE_CHANNEL, Map.of(
                    "type", "documents.items_removed",
                    "messageIds", java.util.List.of("m_1"),
                    "reason", "expired"));

            verifyNoInteractions(pushNotificationService);
        }

        @Test
        // FR-027: giữ dài hạn là thao tác của chính chủ kho
        @DisplayName("documents.item_kept trên kênh kho → không gọi push")
        void itemKeptEvent_doesNotPush() {
            pushHandler.handle(STORE_CHANNEL, Map.of(
                    "type", "documents.item_kept",
                    "messageId", "m_1"));

            verifyNoInteractions(pushNotificationService);
        }

        @Test
        // FR-027: cả tin nhắn thường trong kho cũng im lặng (bất biến từ đợt 1)
        @DisplayName("Tin nhắn có tệp trong kho → không gọi push")
        void messageInStore_doesNotPush() {
            pushHandler.handle(STORE_CHANNEL, Map.of(
                    "type", "message",
                    "contentType", "image",
                    "id", "m_1",
                    "from", "u_alice"));

            verifyNoInteractions(pushNotificationService);
        }
    }
}
