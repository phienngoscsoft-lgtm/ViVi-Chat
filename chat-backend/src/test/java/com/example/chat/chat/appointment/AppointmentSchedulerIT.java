package com.example.chat.chat.appointment;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.outbox.OutboxEventEntity;
import com.example.chat.common.outbox.OutboxEventRepository;
import com.example.chat.notification.PushNotificationService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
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
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Kiểm tra logic kích hoạt nhắc hẹn tới giờ của {@link AppointmentScheduler}:
 * tôn trọng cấu hình remindAll (pill công khai vs push riêng), tính đúng danh
 * sách người nhận push, và tự lặp/hoàn thành.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("AppointmentScheduler — kích hoạt nhắc hẹn tới giờ")
class AppointmentSchedulerIT {

    @Autowired private AppointmentScheduler scheduler;
    @Autowired private AppointmentRepository appointmentRepo;
    @Autowired private AppointmentAssigneeRepository assigneeRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private OutboxEventRepository outboxRepo;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ObjectMapper json;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private PushNotificationService pushNotificationService;

    private String aliceId;
    private String bobId;
    private String dmConversationId;

    @BeforeEach
    void setUp() {
        outboxRepo.deleteAll();
        messageRepo.deleteAll();
        assigneeRepo.deleteAll();
        appointmentRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice", "Alice").getId();
        bobId = saveUser("bob", "Bob").getId();
        dmConversationId = createDmConversation(aliceId, bobId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("remindAll = true (nhắc mọi người)")
    class RemindAll {

        @Test
        @DisplayName("Đến giờ → tạo pill hệ thống + phát push cho cả 2 thành viên (gồm người tạo)")
        void due_createsPill_andPushesAllMembers() {
            // given — nhắc hẹn không lặp, đã tới giờ, nhắc tất cả
            saveDueAppointment("ap_all", aliceId, "none", true);

            // when
            scheduler.processDueAppointments();

            // then — có đúng 1 tin hệ thống (pill) trong hội thoại
            assertThat(messageRepo.count()).as("pill nhắc hẹn được tạo").isEqualTo(1);

            // và push nhắm cả alice (người tạo) lẫn bob
            List<String> pushRecipients = reminderPushRecipientIds();
            assertThat(pushRecipients).containsExactlyInAnyOrder(aliceId, bobId);

            // không lặp → status = completed
            assertThat(appointmentRepo.findById("ap_all").orElseThrow().getStatus())
                    .isEqualTo("completed");
        }

        @Test
        @DisplayName("Lặp hàng ngày → dời thời gian +1 ngày, giữ status active")
        void dailyRepeat_advancesTimeByOneDay() {
            Instant original = Instant.now().minus(5, ChronoUnit.MINUTES);
            var app = new AppointmentEntity("ap_daily", dmConversationId, aliceId, "Uống thuốc",
                    original, "daily", "active", true, Instant.now(), Instant.now());
            appointmentRepo.save(app);

            scheduler.processDueAppointments();

            var reloaded = appointmentRepo.findById("ap_daily").orElseThrow();
            assertThat(reloaded.getStatus()).isEqualTo("active");
            assertThat(reloaded.getAppointmentTime())
                    .isEqualTo(original.plus(1, ChronoUnit.DAYS));
        }
    }

    @Nested
    @DisplayName("remindAll = false (chỉ nhắc một số người)")
    class RemindSome {

        @Test
        @DisplayName("Đến giờ → KHÔNG tạo pill công khai, chỉ push đúng assignee")
        void due_noPill_pushesOnlyAssignees() {
            // given — chỉ nhắc riêng alice
            saveDueAppointment("ap_some", aliceId, "none", false);
            assigneeRepo.save(new AppointmentAssigneeEntity("ap_some", aliceId));

            // when
            scheduler.processDueAppointments();

            // then — không có pill hệ thống nào được tạo
            assertThat(messageRepo.count()).as("không tạo pill khi nhắc riêng").isEqualTo(0);

            // push chỉ nhắm alice, không nhắm bob
            List<String> pushRecipients = reminderPushRecipientIds();
            assertThat(pushRecipients).containsExactly(aliceId);

            assertThat(appointmentRepo.findById("ap_some").orElseThrow().getStatus())
                    .isEqualTo("completed");
        }
    }

    @Nested
    @DisplayName("Avatar trên thông báo nhắc hẹn")
    class NotificationAvatar {

        @Test
        @DisplayName("DM: mỗi người nhận thấy avatar 64px của NGƯỜI CÒN LẠI; người kia chưa có avatar → không có avatarUrl")
        void dm_eachRecipientGetsOtherPersonAvatar() {
            // given — chỉ bob có avatar
            setUserAvatar(bobId, "bob-key");
            saveDueAppointment("ap_dm_avatar", aliceId, "none", true);

            // when
            scheduler.processDueAppointments();

            // then — push: alice thấy mặt bob, bob không có avatar để thấy
            JsonNode aliceRecipient = reminderPushRecipient(aliceId);
            assertThat(aliceRecipient.path("avatarUrl").asText())
                    .isEqualTo("http://localhost:9000/avatars-test/user/bob-key/64.jpg");
            assertThat(reminderPushRecipient(bobId).has("avatarUrl"))
                    .as("alice chưa có avatar → bob nhận thông báo không kèm avatarUrl")
                    .isFalse();

            // và báo động realtime trên kênh cá nhân mang cùng avatar
            assertThat(personalAlert(aliceId).path("avatarUrl").asText())
                    .isEqualTo("http://localhost:9000/avatars-test/user/bob-key/64.jpg");
        }

        @Test
        @DisplayName("Nhóm có avatar: push và báo động realtime mang avatar 64px của NHÓM")
        void room_carriesRoomAvatar() {
            // given — nhóm có avatar, alice là thành viên
            var room = new ConversationEntity("c_room_avatar", ConversationEntity.TYPE_ROOM, null,
                    "Team Backend", aliceId, Instant.now());
            room.setAvatarBaseKey("room-key");
            room.setAvatarMime("image/png");
            conversationRepo.save(room);
            memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId,
                    ConversationMemberEntity.ROLE_ADMIN, Instant.now()));
            appointmentRepo.save(new AppointmentEntity("ap_room_avatar", room.getId(), aliceId, "Họp",
                    Instant.now().minus(1, ChronoUnit.MINUTES), "none", "active", true,
                    Instant.now(), Instant.now()));

            // when
            scheduler.processDueAppointments();

            // then
            String roomAvatar = "http://localhost:9000/avatars-test/room/room-key/64.png";
            assertThat(reminderPushRecipient(aliceId).path("avatarUrl").asText()).isEqualTo(roomAvatar);
            assertThat(personalAlert(aliceId).path("avatarUrl").asText()).isEqualTo(roomAvatar);
        }
    }

    // ----- helpers -----

    private void setUserAvatar(String userId, String baseKey) {
        UserEntity user = userJpa.findById(userId).orElseThrow();
        user.setAvatarBaseKey(baseKey);
        user.setAvatarMime("image/jpeg");
        userJpa.save(user);
    }

    private JsonNode reminderPushRecipient(String userId) {
        return outboxRepo.findAll().stream()
                .map(OutboxEventEntity::getPayload)
                .map(this::parse)
                .filter(node -> "appointment.reminder".equals(node.path("type").asText()))
                .flatMap(node -> java.util.stream.StreamSupport.stream(node.path("recipients").spliterator(), false))
                .filter(recipient -> userId.equals(recipient.path("userId").asText()))
                .findFirst()
                .orElseThrow();
    }

    private JsonNode personalAlert(String userId) {
        return outboxRepo.findAll().stream()
                .filter(event -> ("system:" + userId).equals(event.getChannel()))
                .map(OutboxEventEntity::getPayload)
                .map(this::parse)
                .filter(node -> "appointment.reminder".equals(node.path("type").asText()))
                .findFirst()
                .orElseThrow();
    }

    private List<String> reminderPushRecipientIds() {
        return outboxRepo.findAll().stream()
                .map(OutboxEventEntity::getPayload)
                .map(this::parse)
                .filter(node -> "appointment.reminder".equals(node.path("type").asText()))
                .flatMap(node -> node.path("recipients").findValuesAsText("userId").stream())
                .toList();
    }

    private JsonNode parse(String payload) {
        try {
            return json.readTree(payload);
        } catch (Exception e) {
            throw new RuntimeException(e);
        }
    }

    private void saveDueAppointment(String id, String creatorId, String repeatType, boolean remindAll) {
        Instant dueTime = Instant.now().minus(1, ChronoUnit.MINUTES);
        appointmentRepo.save(new AppointmentEntity(id, dmConversationId, creatorId, "Nhắc hẹn test",
                dueTime, repeatType, "active", remindAll, Instant.now(), Instant.now()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private String createDmConversation(String userA, String userB) {
        var conv = new ConversationEntity("c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                ConversationEntity.TYPE_DM, userA + ":" + userB, null, userA, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), userA, ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), userB, ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        return conv.getId();
    }
}
