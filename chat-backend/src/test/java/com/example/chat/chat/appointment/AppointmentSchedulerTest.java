package com.example.chat.chat.appointment;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

@SpringBootTest
@ActiveProfiles("test")
class AppointmentSchedulerTest {

    @Autowired private AppointmentScheduler scheduler;
    @Autowired private AppointmentRepository appointmentRepo;
    @Autowired private AppointmentAssigneeRepository assigneeRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private com.example.chat.common.outbox.OutboxEventRepository outboxEventRepo;
    @Autowired private com.example.chat.user.UserJpaRepository userJpa;

    @MockBean private CentrifugoClient centrifugoClient;

    private String convId;
    private String aliceId;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        appointmentRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        outboxEventRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = "u_alice_" + UUID.randomUUID().toString().substring(0, 8);
        userJpa.save(new com.example.chat.user.UserEntity(aliceId, "alice", "hash", "Alice", Instant.now()));

        convId = "c_room_" + UUID.randomUUID().toString().substring(0, 8);

        conversationRepo.save(new ConversationEntity(convId, ConversationEntity.TYPE_ROOM, null, "Room Test", aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(convId, aliceId, ConversationMemberEntity.ROLE_ADMIN, Instant.now()));

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Test
    @DisplayName("Scheduler kích hoạt lịch hẹn đến giờ → tạo tin nhắn hệ thống + đổi status thành completed")
    void triggersAppointmentAndCompletes() {
        // given - Lịch hẹn ở quá khứ (đến giờ nhắc)
        var app = new AppointmentEntity(
                "ap_test_1",
                convId,
                aliceId,
                "Họp quan trọng",
                Instant.now().minus(5, ChronoUnit.MINUTES),
                "none",
                "active",
                true,
                Instant.now(),
                Instant.now()
        );
        appointmentRepo.save(app);

        // when
        scheduler.processDueAppointments();

        // then - Đổi trạng thái thành completed
        var updated = appointmentRepo.findById("ap_test_1").orElseThrow();
        assertThat(updated.getStatus()).isEqualTo("completed");

        // Có tin nhắn hệ thống được lưu
        var messages = messageRepo.findAll();
        assertThat(messages).hasSize(1);
        assertThat(messages.get(0).getContentType()).isEqualTo(MessageContentType.SYSTEM);
        assertThat(messages.get(0).getText()).contains("⏰ Nhắc hẹn: Họp quan trọng");

        // Có 3 outbox event: (1) pill hiển thị realtime + (2) sự kiện push nhắc hẹn
        // + (3) báo động realtime tới kênh cá nhân của người nhận
        var outboxEvents = outboxEventRepo.findAll();
        assertThat(outboxEvents).hasSize(3);
        assertThat(outboxEvents).anySatisfy(e -> {
            assertThat(e.getChannel()).isEqualTo("chat:room:" + convId);
            assertThat(e.getPayload()).contains("⏰ Nhắc hẹn: Họp quan trọng");
        });
        assertThat(outboxEvents).anySatisfy(e -> {
            assertThat(e.getPayload()).contains("appointment.reminder");
            assertThat(e.getPayload()).contains(aliceId); // recipient = thành viên nhóm
            // Title push phải mang tên nhóm để phân biệt được nhắc hẹn của nhóm nào
            assertThat(e.getPayload()).contains("\"contextName\":\"Room Test\"");
        });
        // Báo động riêng cho từng người nhận: đây là đường DUY NHẤT tới được khi
        // app đang mở (push foreground bị nuốt, pill thì im với chính người tạo).
        assertThat(outboxEvents).anySatisfy(e -> {
            assertThat(e.getChannel()).isEqualTo("system:" + aliceId);
            assertThat(e.getPayload()).contains("appointment.reminder");
            assertThat(e.getPayload()).contains("Họp quan trọng");
            assertThat(e.getPayload()).contains("\"chatId\":\"" + convId + "\"");
        });
    }

    @Test
    @DisplayName("Scheduler kích hoạt lịch hẹn lặp lại hàng ngày → tạo tin nhắn hệ thống + thời gian cộng thêm 1 ngày")
    void triggersRepeatedAppointmentAndReschedules() {
        // given - Lịch hẹn lặp hàng ngày ở quá khứ
        Instant initialTime = Instant.now().minus(5, ChronoUnit.MINUTES);
        var app = new AppointmentEntity(
                "ap_test_2",
                convId,
                aliceId,
                "Báo cáo hàng ngày",
                initialTime,
                "daily",
                "active",
                true,
                Instant.now(),
                Instant.now()
        );
        appointmentRepo.save(app);

        // when
        scheduler.processDueAppointments();

        // then - Vẫn active nhưng thời gian được dời lên +24h
        var updated = appointmentRepo.findById("ap_test_2").orElseThrow();
        assertThat(updated.getStatus()).isEqualTo("active");
        assertThat(updated.getAppointmentTime()).isEqualTo(initialTime.plus(1, ChronoUnit.DAYS));

        // Có tin nhắn hệ thống được lưu
        var messages = messageRepo.findAll();
        assertThat(messages).hasSize(1);
        assertThat(messages.get(0).getText()).contains("⏰ Nhắc hẹn: Báo cáo hàng ngày");

        // Có 3 outbox event: pill hiển thị + sự kiện push nhắc hẹn + báo động riêng
        var outboxEvents = outboxEventRepo.findAll();
        assertThat(outboxEvents).hasSize(3);
        assertThat(outboxEvents).anySatisfy(e -> {
            assertThat(e.getChannel()).isEqualTo("chat:room:" + convId);
            assertThat(e.getPayload()).contains("⏰ Nhắc hẹn: Báo cáo hàng ngày");
        });
        assertThat(outboxEvents).anySatisfy(e -> assertThat(e.getPayload()).contains("appointment.reminder"));
        assertThat(outboxEvents).anySatisfy(e -> assertThat(e.getChannel()).isEqualTo("system:" + aliceId));
    }

    @Test
    @DisplayName("Nhắc riêng một số người (remindAll=false) → không có pill chung nhưng vẫn báo động riêng")
    void remindOnlyAssignees_stillSendsPersonalAlert() {
        // given — nhắc riêng Alice, không phát pill công khai
        var app = new AppointmentEntity(
                "ap_test_3",
                convId,
                aliceId,
                "Nhắc riêng",
                Instant.now().minus(5, ChronoUnit.MINUTES),
                "none",
                "active",
                false,
                Instant.now(),
                Instant.now()
        );
        appointmentRepo.save(app);
        assigneeRepo.save(new AppointmentAssigneeEntity("ap_test_3", aliceId));

        // when
        scheduler.processDueAppointments();

        // then — không tạo tin hệ thống (pill) nào
        assertThat(messageRepo.findAll()).isEmpty();

        // nhưng người được nhắc vẫn nhận báo động trên kênh cá nhân
        var outboxEvents = outboxEventRepo.findAll();
        assertThat(outboxEvents).anySatisfy(e -> {
            assertThat(e.getChannel()).isEqualTo("system:" + aliceId);
            assertThat(e.getPayload()).contains("appointment.reminder");
            assertThat(e.getPayload()).contains("Nhắc riêng");
        });
    }
}
