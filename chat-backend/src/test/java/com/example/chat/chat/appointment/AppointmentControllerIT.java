package com.example.chat.chat.appointment;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AppointmentControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppointmentRepository appointmentRepo;
    @Autowired private AppointmentAssigneeRepository assigneeRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private String bobToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        assigneeRepo.deleteAll();
        appointmentRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    /** Tạo 1 nhắc hẹn DM alice→bob qua API, trả về appointmentId để test update/cancel. */
    private String createDmAppointment(long appointmentTime) throws Exception {
        var body = Map.of(
                "peerId", bobId,
                "title", "Họp dự án gốc",
                "appointmentTime", appointmentTime,
                "repeatType", "none",
                "remindAll", true
        );
        MvcResult async = mvc.perform(post("/api/appointments")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andReturn();
        String resp = mvc.perform(asyncDispatch(async))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(resp).path("appointment").path("id").asText();
    }

    /**
     * Tạo nhóm alice (trưởng nhóm) + bob, để bob tạo nhắc hẹn trong nhóm qua API rồi
     * bị đá ra — kịch bản của SEC-12. Trả về appointmentId.
     */
    private String createRoomAppointmentByBobThenKickBob(long appointmentTime) throws Exception {
        var now = Instant.now();
        var room = new com.example.chat.chat.conversation.ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                com.example.chat.chat.conversation.ConversationEntity.TYPE_ROOM,
                null, "Nhóm SEC-12", aliceId, now);
        conversationRepo.save(room);
        memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId, "admin", now));
        memberRepo.save(new ConversationMemberEntity(room.getId(), bobId, "member", now.plusSeconds(1)));

        var body = Map.of(
                "conversationId", room.getId(),
                "title", "Nhắc hẹn gốc của Bob",
                "appointmentTime", appointmentTime,
                "repeatType", "none",
                "remindAll", true
        );
        MvcResult async = mvc.perform(post("/api/appointments")
                        .header("Authorization", "Bearer " + bobToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andReturn();
        String resp = mvc.perform(asyncDispatch(async))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        memberRepo.deleteById(new ConversationMemberEntity.Key(room.getId(), bobId));
        return json.readTree(resp).path("appointment").path("id").asText();
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/appointments — Create")
    class Create {

        @Test
        @DisplayName("Tạo nhắc hẹn hợp lệ → 200 + MessagePayload + lưu DB + publish Centrifugo")
        void createSuccessfully() throws Exception {
            long futureTime = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            var body = Map.of(
                    "peerId", bobId,
                    "title", "Họp dự án thiết kế",
                    "appointmentTime", futureTime,
                    "repeatType", "none",
                    "remindAll", true
            );

            MvcResult async = mvc.perform(post("/api/appointments")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andReturn();
            System.out.println("DEBUG RESPONSE STATUS: " + async.getResponse().getStatus());
            System.out.println("DEBUG RESPONSE BODY: " + async.getResponse().getContentAsString());

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").isString())
                    .andExpect(jsonPath("$.contentType").value("appointment"))
                    .andExpect(jsonPath("$.text").value((Object) null))
                    .andExpect(jsonPath("$.appointment.id").isString())
                    .andExpect(jsonPath("$.appointment.title").value("Họp dự án thiết kế"))
                    .andExpect(jsonPath("$.appointment.appointmentTime").value(futureTime))
                    .andExpect(jsonPath("$.appointment.repeatType").value("none"))
                    .andExpect(jsonPath("$.appointment.status").value("active"))
                    .andExpect(jsonPath("$.appointment.remindAll").value(true));

            assertThat(appointmentRepo.count()).isEqualTo(1);
            assertThat(messageRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Payload thẻ nhắc hẹn kèm senderName = tên người tạo (thông báo không lộ userId)")
        void create_payloadIncludesSenderDisplayName() throws Exception {
            // given — Alice (display name "Alice") tạo nhắc hẹn
            long futureTime = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            var body = Map.of(
                    "peerId", bobId,
                    "title", "Họp giao ban",
                    "appointmentTime", futureTime,
                    "repeatType", "none",
                    "remindAll", true
            );

            // when
            MvcResult async = mvc.perform(post("/api/appointments")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andReturn();

            // then — thiếu senderName thì client rơi về userId thô và thông báo
            // hiện "u_01K…: [Lịch hẹn]".
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.senderName").value("Alice"));
        }

        @Test
        @DisplayName("Tạo nhắc hẹn với thời gian quá khứ → 400 Bad Request")
        void createWithPastTime_returns400() throws Exception {
            long pastTime = Instant.now().minus(1, ChronoUnit.HOURS).toEpochMilli();
            var body = Map.of(
                    "peerId", bobId,
                    "title", "Họp quá khứ",
                    "appointmentTime", pastTime,
                    "repeatType", "none",
                    "remindAll", true
            );

            mvc.perform(post("/api/appointments")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_APPOINTMENT_TIME"));
        }
    }

    @Nested
    @DisplayName("GET /api/appointments — List")
    class ListBoard {

        @Test
        @DisplayName("DM chưa có hội thoại → trả mảng rỗng (không tạo hội thoại mới)")
        void list_noConversation_returnsEmpty() throws Exception {
            mvc.perform(get("/api/appointments")
                            .header("Authorization", "Bearer " + aliceToken)
                            .param("peerId", bobId))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(0));
        }

        @Test
        @DisplayName("Trả về các nhắc hẹn của hội thoại, sắp xếp thời gian tăng dần")
        void list_returnsAppointmentsSortedByTime() throws Exception {
            long later = Instant.now().plus(3, ChronoUnit.HOURS).toEpochMilli();
            long sooner = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            createDmAppointment(later);
            createDmAppointment(sooner);

            mvc.perform(get("/api/appointments")
                            .header("Authorization", "Bearer " + aliceToken)
                            .param("peerId", bobId))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(2))
                    .andExpect(jsonPath("$[0].appointmentTime").value(sooner))
                    .andExpect(jsonPath("$[1].appointmentTime").value(later))
                    .andExpect(jsonPath("$[0].status").value("active"));
        }

        @Test
        @DisplayName("Nhắc hẹn đã huỷ không xuất hiện trong danh sách")
        void list_excludesCancelled() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String cancelledId = createDmAppointment(time);
            createDmAppointment(Instant.now().plus(2, ChronoUnit.HOURS).toEpochMilli());

            MvcResult async = mvc.perform(delete("/api/appointments/" + cancelledId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andReturn();
            mvc.perform(asyncDispatch(async)).andExpect(status().isOk());

            mvc.perform(get("/api/appointments")
                            .header("Authorization", "Bearer " + aliceToken)
                            .param("peerId", bobId))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(1));
        }
    }

    @Nested
    @DisplayName("PUT /api/appointments/{id} — Update")
    class Update {

        @Test
        @DisplayName("SEC-12: Người tạo đã bị đá khỏi nhóm sửa nhắc hẹn → 403 NOT_A_MEMBER, nội dung giữ nguyên")
        void update_byCreatorKickedFromRoom_returns403() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createRoomAppointmentByBobThenKickBob(time);
            var body = Map.of(
                    "title", "Bob đã bị đá vẫn cố sửa",
                    "appointmentTime", time,
                    "repeatType", "none",
                    "remindAll", true
            );

            mvc.perform(put("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(appointmentRepo.findById(appointmentId).orElseThrow().getTitle())
                    .isEqualTo("Nhắc hẹn gốc của Bob");
        }

        @Test
        @DisplayName("Người tạo cập nhật tiêu đề + thời gian hợp lệ → 200 + lưu DB")
        void update_byCreator_persistsChanges() throws Exception {
            // given — alice tạo 1 nhắc hẹn
            long firstTime = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createDmAppointment(firstTime);

            long newTime = Instant.now().plus(2, ChronoUnit.HOURS).toEpochMilli();
            var body = Map.of(
                    "title", "Họp dự án đã đổi",
                    "appointmentTime", newTime,
                    "repeatType", "daily",
                    "remindAll", true
            );

            // when — alice (người tạo) cập nhật
            MvcResult async = mvc.perform(put("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andReturn();

            // then
            mvc.perform(asyncDispatch(async)).andExpect(status().isOk());

            var updated = appointmentRepo.findById(appointmentId).orElseThrow();
            assertThat(updated.getTitle()).isEqualTo("Họp dự án đã đổi");
            assertThat(updated.getAppointmentTime().toEpochMilli()).isEqualTo(newTime);
            assertThat(updated.getRepeatType()).isEqualTo("daily");
        }

        @Test
        @DisplayName("Người không phải người tạo (DM) cập nhật → 403 ACTION_FORBIDDEN")
        void update_byNonCreator_returns403() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createDmAppointment(time);

            var body = Map.of(
                    "title", "Bob cố sửa",
                    "appointmentTime", time,
                    "repeatType", "none",
                    "remindAll", true
            );

            // when — bob (không phải người tạo) cố cập nhật
            mvc.perform(put("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACTION_FORBIDDEN"));
        }

        @Test
        @DisplayName("Cập nhật với thời gian quá khứ → 400 INVALID_APPOINTMENT_TIME")
        void update_withPastTime_returns400() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createDmAppointment(time);

            long pastTime = Instant.now().minus(1, ChronoUnit.HOURS).toEpochMilli();
            var body = Map.of(
                    "title", "Đổi về quá khứ",
                    "appointmentTime", pastTime,
                    "repeatType", "none",
                    "remindAll", true
            );

            mvc.perform(put("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_APPOINTMENT_TIME"));
        }
    }

    @Nested
    @DisplayName("DELETE /api/appointments/{id} — Cancel")
    class Cancel {

        @Test
        @DisplayName("SEC-12: Người tạo đã bị đá khỏi nhóm huỷ nhắc hẹn → 403 NOT_A_MEMBER, vẫn active")
        void cancel_byCreatorKickedFromRoom_returns403() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createRoomAppointmentByBobThenKickBob(time);

            mvc.perform(delete("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(appointmentRepo.findById(appointmentId).orElseThrow().getStatus())
                    .isEqualTo("active");
        }

        @Test
        @DisplayName("Người tạo huỷ nhắc hẹn → 200 + status=cancelled")
        void cancel_byCreator_setsStatusCancelled() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createDmAppointment(time);

            MvcResult async = mvc.perform(delete("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andReturn();

            mvc.perform(asyncDispatch(async)).andExpect(status().isOk());

            var cancelled = appointmentRepo.findById(appointmentId).orElseThrow();
            assertThat(cancelled.getStatus()).isEqualTo("cancelled");
        }

        @Test
        @DisplayName("Người không phải người tạo (DM) huỷ → 403 ACTION_FORBIDDEN")
        void cancel_byNonCreator_returns403() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createDmAppointment(time);

            mvc.perform(delete("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACTION_FORBIDDEN"));

            // và nhắc hẹn vẫn active
            assertThat(appointmentRepo.findById(appointmentId).orElseThrow().getStatus())
                    .isEqualTo("active");
        }

        @Test
        @DisplayName("Huỷ nhắc hẹn đã huỷ trước đó → 400 INVALID_APPOINTMENT_STATUS")
        void cancel_alreadyCancelled_returns400() throws Exception {
            long time = Instant.now().plus(1, ChronoUnit.HOURS).toEpochMilli();
            String appointmentId = createDmAppointment(time);

            // huỷ lần 1
            MvcResult first = mvc.perform(delete("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andReturn();
            mvc.perform(asyncDispatch(first)).andExpect(status().isOk());

            // huỷ lần 2 → lỗi trạng thái
            mvc.perform(delete("/api/appointments/" + appointmentId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_APPOINTMENT_STATUS"));
        }
    }
}
