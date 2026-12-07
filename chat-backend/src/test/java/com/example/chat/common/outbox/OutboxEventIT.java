package com.example.chat.common.outbox;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.room.RoomDtos;
import com.example.chat.chat.room.RoomService;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

@SpringBootTest
@ActiveProfiles("test")
class OutboxEventIT {

    @Autowired
    private RoomService roomService;

    @Autowired
    private UserJpaRepository userJpa;

    @Autowired
    private OutboxEventRepository outboxEventRepo;

    @Autowired
    private OutboxEventScheduler outboxEventScheduler;

    @Autowired
    private OutboxGcJob outboxGcJob;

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

        alice = saveUser("alice_outbox", "Alice");
        bob   = saveUser("bob_outbox", "Bob");
        carol = saveUser("carol_outbox", "Carol");
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Test
    @DisplayName("Tạo nhóm thành công -> Các event room.joined được ghi vào outbox và tự động xử lý thành PROCESSED")
    void createRoom_savesEventsToOutboxAndProcessesThem() {
        var req = new RoomDtos.CreateRoomRequest(
                "Outbox Test Room",
                List.of(bob.getId(), carol.getId()),
                null
        );

        // Khi tạo nhóm, RoomService sẽ gọi publishRoomJoined -> ghi các event room.joined vào outbox
        RoomDtos.RoomDto room = roomService.createRoom(alice.getId(), req);
        assertThat(room).isNotNull();

        // Kiểm tra xem các event đã được ghi nhận vào outbox chưa
        // alice.getId() + bob.getId() + carol.getId() -> 3 events
        List<OutboxEventEntity> events = outboxEventRepo.findAll();
        assertThat(events).hasSize(3);

        // Vì sự kiện được xử lý bất đồng bộ ngay sau khi commit, ta dùng Awaitility để đợi nó chuyển thành PROCESSED
        await().atMost(5, TimeUnit.SECONDS).untilAsserted(() -> {
            List<OutboxEventEntity> updatedEvents = outboxEventRepo.findAll();
            assertThat(updatedEvents).allSatisfy(event -> {
                assertThat(event.getStatus()).isEqualTo("PROCESSED");
                assertThat(event.getRetryCount()).isEqualTo(1);
            });
        });
    }

    @Test
    // Rà soát DB 2026-09-26: payload chứa nội dung tin, kể cả tin về sau bị thu hồi
    @DisplayName("Xoá payload định kỳ → chỉ event PROCESSED quá 10 phút mất nội dung; event mới và DEAD_LETTER giữ nguyên")
    void scrubProcessedPayloads_onlyTouchesOldProcessedEvents() {
        // given
        Instant elevenMinutesAgo = Instant.now().minus(Duration.ofMinutes(11));
        var oldProcessed = saveEvent("PROCESSED", elevenMinutesAgo);
        var freshProcessed = saveEvent("PROCESSED", Instant.now());
        var oldDeadLetter = saveEvent("DEAD_LETTER", elevenMinutesAgo);

        // when
        outboxGcJob.scrubProcessedPayloads();

        // then
        assertThat(payloadOf(oldProcessed)).isEqualTo("{}");
        assertThat(payloadOf(freshProcessed)).as("còn trong khoảng điều tra").contains("bí mật");
        assertThat(payloadOf(oldDeadLetter)).as("giữ để điều tra lỗi").contains("bí mật");
    }

    private String saveEvent(String status, Instant createdAt) {
        var event = new OutboxEventEntity("evt_" + UUID.randomUUID(), "chat:dm:test",
                "{\"type\":\"message.created\",\"text\":\"bí mật\"}", createdAt);
        event.setStatus(status);
        return outboxEventRepo.save(event).getId();
    }

    private String payloadOf(String eventId) {
        return outboxEventRepo.findById(eventId).orElseThrow().getPayload();
    }

    @Test
    @DisplayName("Nếu Centrifugo lỗi lúc đầu -> Event ở trạng thái FAILED -> Scheduler chạy lại và chuyển thành PROCESSED khi Centrifugo hoạt động bình thường")
    void errorOnCentrifugo_retriedByScheduler_succeedsEventually() {
        // Cấu hình centrifugoClient ném lỗi lần đầu, sau đó thành công
        when(centrifugoClient.publish(any(), any()))
                .thenReturn(Mono.error(new RuntimeException("Centrifugo is down")))
                .thenReturn(Mono.just(Map.of()));

        var req = new RoomDtos.CreateRoomRequest(
                "Retry Test Room",
                List.of(bob.getId(), carol.getId()),
                null
        );

        // Tạo room
        roomService.createRoom(alice.getId(), req);

        // Đợi event đầu tiên thất bại
        await().atMost(3, TimeUnit.SECONDS).untilAsserted(() -> {
            List<OutboxEventEntity> events = outboxEventRepo.findAll();
            assertThat(events).anyMatch(event -> "FAILED".equals(event.getStatus()));
        });

        // Trigger scheduler thủ công để retry
        outboxEventScheduler.processPendingEvents();

        // Kiểm tra xem event có được chuyển sang PROCESSED sau khi retry không
        await().atMost(5, TimeUnit.SECONDS).untilAsserted(() -> {
            List<OutboxEventEntity> updatedEvents = outboxEventRepo.findAll();
            assertThat(updatedEvents).allMatch(event -> "PROCESSED".equals(event.getStatus()));
        });
    }
}
