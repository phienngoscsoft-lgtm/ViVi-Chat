package com.example.chat.work;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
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

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * IT cho PUT /api/meetings/{id}/status — phản hồi lời mời họp.
 *
 * <p>Endpoint trả toàn bộ thông tin cuộc họp kèm danh sách người tham gia, nên
 * ai được gọi nó chính là ai được đọc cuộc họp.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MeetingControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MeetingJpaRepository meetingJpa;
    @Autowired private MeetingParticipantJpaRepository participantJpa;
    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity creator;
    private UserEntity invitee;
    private UserEntity outsider;
    private String creatorToken;
    private String inviteeToken;
    private String outsiderToken;

    @BeforeEach
    void setUp() {
        removeMeetings();
        creator = saveUser("meeting_creator");
        invitee = saveUser("meeting_invitee");
        outsider = saveUser("meeting_outsider");
        creatorToken = jwt.issue(creator.getId(), creator.getUsername());
        inviteeToken = jwt.issue(invitee.getId(), invitee.getUsername());
        outsiderToken = jwt.issue(outsider.getId(), outsider.getUsername());
    }

    // meetings.creator_id tham chiếu users KHÔNG cascade: để lại cuộc họp là làm
    // hỏng `userJpa.deleteAll()` của các bộ IT khác dùng chung CSDL test.
    @AfterEach
    void tearDown() {
        removeMeetings();
        userJpa.deleteAllById(List.of(creator.getId(), invitee.getId(), outsider.getId()));
    }

    @Nested
    @DisplayName("PUT /api/meetings/{id}/status")
    class RespondToMeeting {

        @Test
        @DisplayName("Người được mời chấp nhận → 200, trạng thái chuyển accepted")
        void respond_invitee_returns200AndUpdatesStatus() throws Exception {
            String meetingId = createMeetingInviting(invitee.getId());

            mvc.perform(put("/api/meetings/" + meetingId + "/status")
                            .param("status", "accepted")
                            .header("Authorization", "Bearer " + inviteeToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.participants[?(@.userId == '" + invitee.getId()
                            + "')].status").value("accepted"));
        }

        @Test
        @DisplayName("Người tạo cập nhật trạng thái của chính mình → 200")
        void respond_creator_returns200() throws Exception {
            String meetingId = createMeetingInviting(invitee.getId());

            mvc.perform(put("/api/meetings/" + meetingId + "/status")
                            .param("status", "declined")
                            .header("Authorization", "Bearer " + creatorToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Người không được mời, biết id → 404 như cuộc họp không tồn tại, không tự được thêm vào")
        void respond_outsider_returns404AndIsNotAdded() throws Exception {
            // given
            String meetingId = createMeetingInviting(invitee.getId());

            // when
            var body = mvc.perform(put("/api/meetings/" + meetingId + "/status")
                            .param("status", "accepted")
                            .header("Authorization", "Bearer " + outsiderToken))
                    .andExpect(status().isNotFound())
                    .andReturn().getResponse()
                    .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            // then
            assertThat(body).as("không được lộ tiêu đề cuộc họp").doesNotContain("Họp kín");
            assertThat(participantJpa.findByMeetingIdAndUserId(meetingId, outsider.getId()))
                    .as("người ngoài không được tự chèn vào danh sách tham gia").isEmpty();
            mvc.perform(get("/api/meetings/my").header("Authorization", "Bearer " + outsiderToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$").isEmpty());
        }

        @Test
        @DisplayName("Cuộc họp không tồn tại → 404")
        void respond_unknownMeeting_returns404() throws Exception {
            mvc.perform(put("/api/meetings/meet_khong_ton_tai/status")
                            .param("status", "accepted")
                            .header("Authorization", "Bearer " + inviteeToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("POST /api/meetings — Tạo cuộc họp")
    class CreateMeeting {

        @Test
        @DisplayName("SEC-25: Mời người không tồn tại → 400 INVALID_PARTICIPANT, không tạo cuộc họp")
        void create_withUnknownParticipant_returns400() throws Exception {
            Instant start = Instant.now().plus(1, ChronoUnit.HOURS);

            mvc.perform(post("/api/meetings")
                            .header("Authorization", "Bearer " + creatorToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "title", "Họp",
                                    "startTime", start.toString(),
                                    "endTime", start.plus(1, ChronoUnit.HOURS).toString(),
                                    "participantUserIds", List.of("u_khong_ton_tai")))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_PARTICIPANT"));

            assertThat(meetingJpa.count()).isZero();
        }

        @Test
        @DisplayName("SEC-25: Gắn vào hội thoại mình không phải thành viên → 403 NOT_A_MEMBER")
        void create_inConversationNotMember_returns403() throws Exception {
            Instant start = Instant.now().plus(1, ChronoUnit.HOURS);

            mvc.perform(post("/api/meetings")
                            .header("Authorization", "Bearer " + outsiderToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "title", "Họp",
                                    "startTime", start.toString(),
                                    "endTime", start.plus(1, ChronoUnit.HOURS).toString(),
                                    "conversationId", "c_khong_phai_cua_toi"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }
    }

    private String createMeetingInviting(String inviteeId) throws Exception {
        Instant start = Instant.now().plus(1, ChronoUnit.HOURS);
        var body = mvc.perform(post("/api/meetings")
                        .header("Authorization", "Bearer " + creatorToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "title", "Họp kín",
                                "startTime", start.toString(),
                                "endTime", start.plus(1, ChronoUnit.HOURS).toString(),
                                "participantUserIds", List.of(inviteeId)))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(body).path("id").asText();
    }

    private void removeMeetings() {
        participantJpa.deleteAll();
        meetingJpa.deleteAll();
    }

    private UserEntity saveUser(String usernamePrefix) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, usernamePrefix + "_" + id.substring(2, 8),
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                usernamePrefix, Instant.now()));
    }
}
