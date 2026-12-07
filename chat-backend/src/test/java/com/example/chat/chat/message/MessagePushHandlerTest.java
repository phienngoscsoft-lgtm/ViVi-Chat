package com.example.chat.chat.message;

import com.example.chat.avatar.AvatarProperties;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("MessagePushHandler — push tin nhắn cá nhân (DM / nhóm / @mention)")
class MessagePushHandlerTest {

    private static final String AVATAR_PUBLIC_BASE_URL = "http://localhost:9000/avatars";

    private PushNotificationService pushNotificationService;
    private UserRepository userRepo;
    private ConversationRepository conversationRepo;
    private ConversationMemberRepository memberRepo;
    private AvatarProperties avatarProperties;

    private MessagePushHandler handler;

    @BeforeEach
    void setUp() {
        pushNotificationService = mock(PushNotificationService.class);
        userRepo = mock(UserRepository.class);
        conversationRepo = mock(ConversationRepository.class);
        memberRepo = mock(ConversationMemberRepository.class);
        avatarProperties = new AvatarProperties("avatars", AVATAR_PUBLIC_BASE_URL, 5_242_880L, null);
        MentionUtils mentionUtils = new MentionUtils(userRepo);
        handler = new MessagePushHandler(pushNotificationService, userRepo, conversationRepo, memberRepo, avatarProperties, mentionUtils);
    }

    private User sender(String id, String displayName) {
        return new User(id, "u_" + id, "hash", displayName, Instant.now(), null, null);
    }

    private User senderWithAvatar(String id, String displayName, String avatarBaseKey) {
        return new User(id, "u_" + id, "hash", displayName, Instant.now(), avatarBaseKey, "image/png");
    }

    private ConversationMemberEntity member(String userId) {
        var m = mock(ConversationMemberEntity.class);
        when(m.getUserId()).thenReturn(userId);
        return m;
    }

    @Nested
    @DisplayName("supports")
    class Supports {
        @Test
        @DisplayName("Chỉ nhận eventType 'message'")
        void supportsOnlyMessage() {
            assertThat(handler.supports("message")).isTrue();
            assertThat(handler.supports("room.joined")).isFalse();
            assertThat(handler.supports(null)).isFalse();
        }
    }

    @Nested
    @DisplayName("Kho cá nhân (My Documents)")
    class SelfStore {

        // FR-007 (Feature 030): người gửi và người nhận là một nên push chỉ là tiếng ồn
        @Test
        @DisplayName("Tin gửi vào kho cá nhân → không gửi push nào")
        void selfStoreMessage_neverPushes() {
            handler.handle("chat:self:u1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_self", "from", "u1", "to", "c_store", "text", "ghi chú riêng"));

            verifyNoInteractions(pushNotificationService);
        }

        @Test
        @DisplayName("Tin có tệp gửi vào kho cá nhân → cũng không gửi push")
        void selfStoreFileMessage_neverPushes() {
            handler.handle("chat:self:u1", Map.of(
                    "type", "message", "contentType", "file",
                    "id", "m_self_file", "from", "u1", "to", "c_store"));

            verifyNoInteractions(pushNotificationService);
        }
    }

    @Nested
    @DisplayName("DM")
    class Dm {

        @Test
        @DisplayName("Tin DM text → gửi push cho người nhận với tên người gửi + nội dung")
        void dmText_pushesToRecipient() {
            // given
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            // when
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            // then
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService, times(1)).sendPushNotification(
                    eq("u2"), eq("Alice"), eq("Xin chào"), dataCaptor.capture());
            Map<String, String> data = dataCaptor.getValue();
            assertThat(data.get("chatId")).isEqualTo("u1");
            assertThat(data.get("isRoom")).isEqualTo("false");
            assertThat(data.get("messageId")).isEqualTo("m_abc");
        }

        @Test
        @DisplayName("Tin DM ảnh không có text → body fallback '[Hình ảnh]'")
        void dmImage_fallbackBody() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "image",
                    "id", "m_img", "from", "u1", "to", "u2"));

            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("[Hình ảnh]"), any());
        }

        @Test
        @DisplayName("Tin DM file có tên → body hiển thị '[Tài liệu] tên_file' (giữ nhãn, kèm tên)")
        void dmFileWithName_bodyIsLabelPlusFileName() {
            // given — tin file đính kèm tên gốc "a.pdf"
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            // when
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "file",
                    "id", "m_file", "from", "u1", "to", "u2",
                    "attachment", Map.of("name", "a.pdf")));

            // then
            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("[Tài liệu] a.pdf"), any());
        }

        @Test
        @DisplayName("Tin DM file không có tên → body fallback '[Tài liệu]'")
        void dmFileWithoutName_fallbackBody() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "file",
                    "id", "m_file", "from", "u1", "to", "u2"));

            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("[Tài liệu]"), any());
        }

        @Test
        @DisplayName("Tin DM file tên quá dài → rút gọn nhưng giữ đuôi mở rộng")
        void dmFileLongName_truncatedKeepingExtension() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            String longName = "bao_cao_tai_chinh_quy_4_nam_2025_ban_cuoi_cung_da_duyet.xlsx";

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "file",
                    "id", "m_file", "from", "u1", "to", "u2",
                    "attachment", Map.of("name", longName)));

            ArgumentCaptor<String> bodyCaptor = ArgumentCaptor.forClass(String.class);
            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), bodyCaptor.capture(), any());
            String body = bodyCaptor.getValue();
            assertThat(body).startsWith("[Tài liệu] ").contains("…").endsWith(".xlsx");
        }

        @Test
        @DisplayName("Tin DM ảnh có tên file → vẫn dùng nhãn '[Hình ảnh]' (không lộ tên tự sinh)")
        void dmImageWithName_stillUsesLabel() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "image",
                    "id", "m_img", "from", "u1", "to", "u2",
                    "attachment", Map.of("name", "IMG_2381.jpg")));

            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("[Hình ảnh]"), any());
        }

        @Test
        @DisplayName("Tin DM có :v → push hiện 😃 (thông báo không vẽ được biểu tượng :v)")
        void dmChompEmoticon_pushBodyUsesEmoji() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_v", "from", "u1", "to", "u2", "text", "haha :v"));

            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("haha 😃"), any());
        }

        @Test
        @DisplayName("Người gửi không tồn tại → tên hiển thị fallback 'Ai đó'")
        void dmUnknownSender_fallbackName() {
            when(userRepo.findById("u1")).thenReturn(Optional.empty());

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_x", "from", "u1", "to", "u2", "text", "hi"));

            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Ai đó"), eq("hi"), any());
        }
    }

    @Nested
    @DisplayName("Nhóm")
    class Room {

        @Test
        @DisplayName("Tin nhóm → push cho mọi thành viên trừ người gửi; người được @mention có nội dung nổi bật")
        void roomMessage_pushesToOthers_mentionHighlighted() {
            // given — nhóm r1 gồm u1 (người gửi), u2, u3; u3 được @mention
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var room = mock(ConversationEntity.class);
            when(room.getName()).thenReturn("Team Dev");
            when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
            var members = List.of(member("u1"), member("u2"), member("u3"));
            when(memberRepo.findByConversationId("r1")).thenReturn(members);

            // when
            handler.handle("chat:room:r1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_r", "from", "u1", "text", "Xong chưa",
                    "mentionedUserIds", List.of("u3")));

            // then — u1 (người gửi) bị bỏ qua; u2 nhận thường; u3 nhận dạng nhắc-đến
            verify(pushNotificationService, never()).sendPushNotification(eq("u1"), any(), any(), any());
            verify(pushNotificationService).sendPushNotification(
                    eq("u2"), eq(PushNotificationService.GROUP_TITLE_BADGE + "Team Dev"),
                    eq("Alice: Xong chưa"), any());
            verify(pushNotificationService).sendPushNotification(
                    eq("u3"), eq(PushNotificationService.GROUP_TITLE_BADGE + "Team Dev"),
                    eq("Alice đã nhắc đến bạn: Xong chưa"), any());
        }

        @Test
        @DisplayName("mentionsAll=true → mọi thành viên đều nhận dạng nhắc-đến")
        void roomMentionsAll_allHighlighted() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var room = mock(ConversationEntity.class);
            when(room.getName()).thenReturn("Team");
            when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
            var members = List.of(member("u1"), member("u2"));
            when(memberRepo.findByConversationId("r1")).thenReturn(members);

            handler.handle("chat:room:r1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_r", "from", "u1", "text", "@all họp", "mentionsAll", true));

            verify(pushNotificationService).sendPushNotification(
                    eq("u2"), eq(PushNotificationService.GROUP_TITLE_BADGE + "Team"),
                    eq("Alice đã nhắc đến bạn: @all họp"), any());
        }

        @Test
        @DisplayName("Nhóm không tồn tại → không gửi push nào")
        void roomNotFound_noPush() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            when(conversationRepo.findById("r_missing")).thenReturn(Optional.empty());

            handler.handle("chat:room:r_missing", Map.of(
                    "type", "message", "contentType", "text", "id", "m", "from", "u1", "text", "hi"));

            verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
        }
    }

    @Nested
    @DisplayName("Id hội thoại trong data — để push kèm được số chưa đọc của riêng hội thoại")
    class ConversationIdInData {

        private Map<String, String> dataSentTo(String recipientId) {
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService).sendPushNotification(
                    eq(recipientId), any(), any(), dataCaptor.capture());
            return dataCaptor.getValue();
        }

        @Test
        @DisplayName("DM đã có bản ghi hội thoại → data mang id hội thoại thật, không phải id người gửi")
        void dm_carriesRealConversationId() {
            // given — chatId của DM là id người gửi (khoá điều hướng), nên phải gửi id hội thoại riêng
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var dm = mock(ConversationEntity.class);
            when(dm.getId()).thenReturn("c_dm");
            when(conversationRepo.findByDmKey("u1_u2")).thenReturn(Optional.of(dm));

            // when
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            // then
            assertThat(dataSentTo("u2"))
                    .containsEntry(PushNotificationService.CONVERSATION_ID_DATA_KEY, "c_dm")
                    .containsEntry("chatId", "u1");
        }

        @Test
        @DisplayName("Tin đầu tiên của DM, chưa có bản ghi hội thoại → vẫn gửi push, chỉ thiếu id hội thoại")
        void firstDmMessage_pushesWithoutConversationId() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            assertThat(dataSentTo("u2"))
                    .doesNotContainKey(PushNotificationService.CONVERSATION_ID_DATA_KEY);
        }

        @Test
        @DisplayName("Tin nhóm → data mang id của nhóm")
        void room_carriesRoomId() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var room = mock(ConversationEntity.class);
            when(room.getName()).thenReturn("Team Dev");
            when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
            var members = List.of(member("u1"), member("u2"));
            when(memberRepo.findByConversationId("r1")).thenReturn(members);

            handler.handle("chat:room:r1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_r", "from", "u1", "text", "Xong chưa"));

            assertThat(dataSentTo("u2"))
                    .containsEntry(PushNotificationService.CONVERSATION_ID_DATA_KEY, "r1");
        }
    }

    @Nested
    @DisplayName("Tắt tiếng hội thoại chặn push nền")
    class Muted {

        private ConversationMemberEntity mutedMember(String userId) {
            var m = member(userId);
            when(m.isMutedNow()).thenReturn(true);
            return m;
        }

        @Test
        @DisplayName("DM đang tắt tiếng → không đẩy push cho người nhận")
        void mutedDm_noPush() {
            // given — u2 đã tắt tiếng DM với u1
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var dm = mock(ConversationEntity.class);
            when(dm.getId()).thenReturn("c_dm");
            when(conversationRepo.findByDmKey("u1_u2")).thenReturn(Optional.of(dm));
            var mutedRecipient = mutedMember("u2");
            when(memberRepo.findById(new ConversationMemberEntity.Key("c_dm", "u2")))
                    .thenReturn(Optional.of(mutedRecipient));

            // when
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            // then
            verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
        }

        @Test
        @DisplayName("DM chưa có bản ghi hội thoại (tin đầu tiên) → vẫn đẩy push bình thường")
        void dmWithoutConversationRow_stillPushes() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            when(conversationRepo.findByDmKey("u1_u2")).thenReturn(Optional.empty());

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("Xin chào"), any());
        }

        @Test
        @DisplayName("Thành viên nhóm tắt tiếng → bị bỏ qua, thành viên khác vẫn nhận")
        void mutedRoomMember_isSkipped() {
            // given — nhóm r1: u1 gửi, u2 tắt tiếng, u3 bình thường
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var room = mock(ConversationEntity.class);
            when(room.getName()).thenReturn("Team Dev");
            when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
            var members = List.of(member("u1"), mutedMember("u2"), member("u3"));
            when(memberRepo.findByConversationId("r1")).thenReturn(members);

            // when
            handler.handle("chat:room:r1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_r", "from", "u1", "text", "Xong chưa"));

            // then
            verify(pushNotificationService, never()).sendPushNotification(eq("u2"), any(), any(), any());
            verify(pushNotificationService).sendPushNotification(eq("u3"), any(), eq("Alice: Xong chưa"), any());
        }

        @Test
        @DisplayName("Thành viên tắt tiếng NHƯNG bị @mention → vẫn nhận push (khớp luật của client)")
        void mutedRoomMemberMentioned_stillPushed() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));
            var room = mock(ConversationEntity.class);
            when(room.getName()).thenReturn("Team Dev");
            when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
            var members = List.of(member("u1"), mutedMember("u2"));
            when(memberRepo.findByConversationId("r1")).thenReturn(members);

            handler.handle("chat:room:r1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_r", "from", "u1", "text", "giúp mình với",
                    "mentionedUserIds", List.of("u2")));

            verify(pushNotificationService).sendPushNotification(
                    eq("u2"), any(), eq("Alice đã nhắc đến bạn: giúp mình với"), any());
        }
    }

    @Nested
    @DisplayName("Avatar người gửi trong data payload (feature 032)")
    class Avatar {

        @Test
        @DisplayName("DM, người gửi có avatar → data.avatarUrl là bản 64px của người gửi")
        void dmSenderWithAvatar_dataHasSmallAvatarUrl() {
            // given
            when(userRepo.findById("u1")).thenReturn(Optional.of(senderWithAvatar("u1", "Alice", "bk1")));

            // when
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            // then
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("Xin chào"), dataCaptor.capture());
            assertThat(dataCaptor.getValue().get("avatarUrl"))
                    .isEqualTo(AVATAR_PUBLIC_BASE_URL + "/user/bk1/64.png");
        }

        @Test
        @DisplayName("DM, người gửi chưa có avatar → data không có field avatarUrl")
        void dmSenderWithoutAvatar_dataHasNoAvatarUrl() {
            when(userRepo.findById("u1")).thenReturn(Optional.of(sender("u1", "Alice")));

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_abc", "from", "u1", "to", "u2", "text", "Xin chào"));

            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Alice"), eq("Xin chào"), dataCaptor.capture());
            assertThat(dataCaptor.getValue()).doesNotContainKey("avatarUrl");
        }

        @Test
        @DisplayName("Người gửi không tồn tại → data không có avatarUrl (không throw)")
        void unknownSender_dataHasNoAvatarUrl() {
            when(userRepo.findById("u1")).thenReturn(Optional.empty());

            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_x", "from", "u1", "to", "u2", "text", "hi"));

            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService).sendPushNotification(eq("u2"), eq("Ai đó"), eq("hi"), dataCaptor.capture());
            assertThat(dataCaptor.getValue()).doesNotContainKey("avatarUrl");
        }

        @Test
        @DisplayName("Nhóm → avatarUrl trong data là avatar NGƯỜI GỬI cụ thể, gửi tới mọi thành viên khác")
        void roomMessage_dataAvatarUrlIsSenderNotRoom() {
            // given — nhóm r1: u1 (người gửi, có avatar riêng) gửi tin cho u2
            when(userRepo.findById("u1")).thenReturn(Optional.of(senderWithAvatar("u1", "Alice", "bk1")));
            var room = mock(ConversationEntity.class);
            when(room.getName()).thenReturn("Team Dev");
            when(conversationRepo.findById("r1")).thenReturn(Optional.of(room));
            var members = List.of(member("u1"), member("u2"));
            when(memberRepo.findByConversationId("r1")).thenReturn(members);

            // when
            handler.handle("chat:room:r1", Map.of(
                    "type", "message", "contentType", "text",
                    "id", "m_r", "from", "u1", "text", "Xong chưa"));

            // then — avatarUrl là của Alice (u1, người gửi), không phải một trường avatar nhóm nào khác
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService).sendPushNotification(
                    eq("u2"), eq(PushNotificationService.GROUP_TITLE_BADGE + "Team Dev"),
                    eq("Alice: Xong chưa"), dataCaptor.capture());
            assertThat(dataCaptor.getValue().get("avatarUrl"))
                    .isEqualTo(AVATAR_PUBLIC_BASE_URL + "/user/bk1/64.png");
        }
    }

    @Nested
    @DisplayName("Không đẩy push kiểu message")
    class Skipped {

        @Test
        @DisplayName("contentType=system → không đẩy push (tin hệ thống)")
        void systemContent_noPush() {
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "system",
                    "id", "m_sys", "from", "u1", "to", "u2", "text", "Nhóm đã tạo"));

            verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
        }

        @Test
        @DisplayName("contentType=appointment → không đẩy push kiểu message (có đường push nhắc hẹn riêng)")
        void appointmentContent_noPush() {
            handler.handle("chat:dm:u1_u2", Map.of(
                    "type", "message", "contentType", "appointment",
                    "id", "m_appt", "from", "u1", "to", "u2"));

            verify(pushNotificationService, never()).sendPushNotification(any(), any(), any(), any());
        }
    }
}
