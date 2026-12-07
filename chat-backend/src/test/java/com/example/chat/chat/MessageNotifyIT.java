package com.example.chat.chat;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.dm.DmService;
import com.example.chat.chat.room.RoomDtos;
import com.example.chat.chat.room.RoomMessageService;
import com.example.chat.chat.room.RoomService;
import com.example.chat.common.outbox.OutboxEventEntity;
import com.example.chat.common.outbox.OutboxEventRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Feature — Thông báo in-app cho TIN NHẮN ĐẦU TIÊN của cuộc trò chuyện mới.
 *
 * <p>Khi gửi tin đầu tiên (DM mới / nhóm mới), người nhận chưa kịp subscribe kênh
 * chat tương ứng nên sẽ lỡ tin qua realtime thường. Backend phải phát thêm event
 * {@code message.notify} lên kênh cá nhân {@code system:<recipientId>} để client hiện
 * thông báo in-app. Các test dưới đây verify event này được ghi vào outbox đúng cho
 * tin đầu tiên và KHÔNG lặp lại cho các tin sau.
 */
@SpringBootTest
@ActiveProfiles("test")
class MessageNotifyIT {

    private static final String NOTIFY_MARKER = "\"type\":\"message.notify\"";

    @Autowired
    private DmService dmService;

    @Autowired
    private RoomService roomService;

    @Autowired
    private RoomMessageService roomMessageService;

    @Autowired
    private UserJpaRepository userJpa;

    @Autowired
    private OutboxEventRepository outboxEventRepo;

    @Autowired
    private com.example.chat.chat.message.MessageRepository messageRepo;

    @Autowired
    private com.example.chat.chat.conversation.ConversationMemberRepository memberRepo;

    @Autowired
    private com.example.chat.chat.conversation.ConversationRepository conversationRepo;

    @MockBean
    private CentrifugoClient centrifugoClient;

    private UserEntity alice;
    private UserEntity bob;
    private UserEntity carol;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        outboxEventRepo.deleteAll();
        userJpa.deleteAll();

        alice = saveUser("alice_notify", "Alice");
        bob = saveUser("bob_notify", "Bob");
        carol = saveUser("carol_notify", "Carol");
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private DmDtos.SendMessageRequest text(String content) {
        return new DmDtos.SendMessageRequest(content, null, null, null, null, null, null, null, null, null, null);
    }

    /** Các event message.notify hiện có trong outbox (channel + payload). */
    private List<OutboxEventEntity> notifyEvents() {
        return outboxEventRepo.findAll().stream()
                .filter(e -> e.getPayload() != null && e.getPayload().contains(NOTIFY_MARKER))
                .toList();
    }

    @Nested
    @DisplayName("DM — tin nhắn đầu tiên")
    class DirectMessage {

        @Test
        @DisplayName("Gửi tin đầu tiên tới người mới → phát message.notify lên system:<peerId> với đủ thông tin")
        void firstDmMessage_publishesMessageNotifyToPeer() {
            // when — Alice gửi tin đầu tiên cho Bob (chưa từng có DM)
            dmService.send(alice.getId(), bob.getId(), text("Xin chào Bob")).block();

            // then — có đúng 1 event message.notify, gửi cho Bob, kèm senderName + nội dung
            var notifies = notifyEvents();
            assertThat(notifies).hasSize(1);
            var event = notifies.get(0);
            assertThat(event.getChannel()).isEqualTo("system:" + bob.getId());
            assertThat(event.getPayload())
                    .contains("\"isRoom\":false")
                    .contains("\"from\":\"" + alice.getId() + "\"")
                    .contains("\"senderName\":\"Alice\"")
                    .contains("Xin chào Bob");
        }

        @Test
        @DisplayName("Gửi tin thứ hai trong DM đã tồn tại → KHÔNG phát thêm message.notify")
        void secondDmMessage_doesNotPublishMessageNotify() {
            // given — đã có tin đầu tiên
            dmService.send(alice.getId(), bob.getId(), text("Tin 1")).block();
            outboxEventRepo.deleteAll();

            // when — gửi tin thứ hai
            dmService.send(alice.getId(), bob.getId(), text("Tin 2")).block();

            // then — không có message.notify nào nữa
            assertThat(notifyEvents()).isEmpty();
        }

        @Test
        @DisplayName("Tin có nhắc tên → notify mang TÊN người, không phải chuỗi <@userId> thô")
        void messageWithMention_publishesResolvedName() {
            // given / when — Alice nhắc Bob bằng tham chiếu như client gửi lên
            dmService.send(alice.getId(), bob.getId(),
                    text("<@" + bob.getId() + "> xem giúp nhé")).block();

            // then — payload này là nguồn của thông báo in-app và dòng xem trước
            // trong danh sách hội thoại, nên chuỗi thô lọt ra là người dùng thấy ngay.
            var payload = notifyEvents().get(0).getPayload();
            assertThat(payload).contains("@Bob xem giúp nhé");
            assertThat(payload)
                    .as("không được lộ tham chiếu thô ra ngoài khung chat")
                    .doesNotContain("<@" + bob.getId() + ">");
        }
    }

    @Nested
    @DisplayName("Nhóm — tin nhắn đầu tiên")
    class RoomMessage {

        private String createRoom() {
            var req = new RoomDtos.CreateRoomRequest(
                    "Nhóm test notify",
                    List.of(bob.getId(), carol.getId()),
                    null);
            return roomService.createRoom(alice.getId(), req).id();
        }

        @Test
        @DisplayName("Tin nhắn (non-system) đầu tiên của nhóm → phát message.notify cho mọi thành viên trừ người gửi")
        void firstRoomMessage_publishesMessageNotifyToOtherMembers() {
            // given — nhóm mới (chỉ có tin hệ thống "Nhóm đã được tạo")
            String roomId = createRoom();
            outboxEventRepo.deleteAll();

            // when — Alice gửi tin đầu tiên
            roomMessageService.sendMessage(alice.getId(), roomId, text("Chào cả nhóm")).block();

            // then — Bob và Carol nhận message.notify; Alice (người gửi) thì không
            var notifies = notifyEvents();
            assertThat(notifies).hasSize(2);
            assertThat(notifies).allSatisfy(e -> assertThat(e.getPayload())
                    .contains("\"isRoom\":true")
                    .contains("\"senderName\":\"Alice\""));
            assertThat(notifies).extracting(OutboxEventEntity::getChannel)
                    .containsExactlyInAnyOrder(
                            "system:" + bob.getId(), "system:" + carol.getId());
        }

        @Test
        @DisplayName("Tin nhắn thứ hai của nhóm → KHÔNG phát thêm message.notify")
        void secondRoomMessage_doesNotPublishMessageNotify() {
            // given — đã có tin đầu tiên của người dùng
            String roomId = createRoom();
            roomMessageService.sendMessage(alice.getId(), roomId, text("Tin 1")).block();
            outboxEventRepo.deleteAll();

            // when — gửi tin thứ hai
            roomMessageService.sendMessage(bob.getId(), roomId, text("Tin 2")).block();

            // then — không có message.notify nào nữa
            assertThat(notifyEvents()).isEmpty();
        }
    }
}
