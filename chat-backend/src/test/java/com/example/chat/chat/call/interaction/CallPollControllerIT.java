package com.example.chat.chat.call.interaction;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.call.CallParticipantRepository;
import com.example.chat.chat.call.CallRepository;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.outbox.OutboxEventRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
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
import reactor.core.publisher.Mono;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("CallPollController — Bình chọn trong cuộc gọi (022)")
class CallPollControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private CallRepository callRepo;
    @Autowired private CallParticipantRepository participantRepo;
    @Autowired private CallPollRepository pollRepo;
    @Autowired private OutboxEventRepository outboxRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String hostId;   // alice = người khởi tạo cuộc gọi = host
    private String guestId;  // bob = participant
    private String outsiderId; // carol = không trong cuộc gọi
    private String hostToken;
    private String guestToken;
    private String outsiderToken;

    @BeforeEach
    void setUp() {
        participantRepo.deleteAll();
        pollRepo.deleteAll();
        callRepo.deleteAll();
        outboxRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var carol = saveUser("carol", "Carol");
        hostId = alice.getId();
        guestId = bob.getId();
        outsiderId = carol.getId();
        hostToken = jwt.issue(hostId, "alice");
        guestToken = jwt.issue(guestId, "bob");
        outsiderToken = jwt.issue(outsiderId, "carol");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    /** Cuộc gọi DM alice→bob đã ACTIVE (alice host + bob JOINED). Trả callId. */
    private String activeDmCall() throws Exception {
        String resp = mvc.perform(post("/api/calls")
                        .header("Authorization", "Bearer " + hostToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("peerId", guestId, "mediaType", "audio"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        String callId = json.readTree(resp).path("call").path("id").asText();
        mvc.perform(post("/api/calls/" + callId + "/accept")
                        .header("Authorization", "Bearer " + guestToken))
                .andExpect(status().isOk());
        return callId;
    }

    private JsonNode createPoll(String callId, String token, String type, List<String> options)
            throws Exception {
        String resp = mvc.perform(post("/api/calls/" + callId + "/polls")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "question", "Chọn khung giờ họp?",
                                "type", type,
                                "options", options))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return json.readTree(resp);
    }

    @Nested
    @DisplayName("POST /api/calls/{callId}/polls — Tạo bình chọn")
    class Create {

        @Test
        @DisplayName("Host tạo poll single hợp lệ → 200 + kiểu single, chưa đóng, các phương án voteCount=0")
        void create_byHostSingle_returnsOpenPollWithZeroVotes() throws Exception {
            // FR-001, FR-005
            String callId = activeDmCall();

            JsonNode poll = createPoll(callId, hostToken, "single", List.of("9h", "14h", "16h"));

            assertThat(poll.path("type").asText()).isEqualTo("single");
            assertThat(poll.path("closed").asBoolean()).isFalse();
            assertThat(poll.path("options")).hasSize(3);
            assertThat(poll.path("options").get(0).path("voteCount").asInt()).isZero();
        }

        @Test
        @DisplayName("Người không phải host tạo poll → 403 NOT_HOST")
        void create_byNonHost_returns403() throws Exception {
            // FR-014
            String callId = activeDmCall();

            mvc.perform(post("/api/calls/" + callId + "/polls")
                            .header("Authorization", "Bearer " + guestToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "question", "?", "type", "single",
                                    "options", List.of("a", "b")))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_HOST"));
        }

        @Test
        @DisplayName("Tạo poll khi đã có một poll đang mở → 409 POLL_ALREADY_OPEN")
        void create_whenPollAlreadyOpen_returns409() throws Exception {
            // R6: tối đa một poll mở/lúc
            String callId = activeDmCall();
            createPoll(callId, hostToken, "single", List.of("a", "b"));

            mvc.perform(post("/api/calls/" + callId + "/polls")
                            .header("Authorization", "Bearer " + hostToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "question", "Câu 2?", "type", "single",
                                    "options", List.of("c", "d")))))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("POLL_ALREADY_OPEN"));
        }

        @Test
        @DisplayName("Tạo poll chỉ 1 phương án → 400 INVALID_OPTIONS")
        void create_withOneOption_returns400() throws Exception {
            // FR-002: cần ≥2 phương án
            String callId = activeDmCall();

            mvc.perform(post("/api/calls/" + callId + "/polls")
                            .header("Authorization", "Bearer " + hostToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "question", "Chỉ một?", "type", "single",
                                    "options", List.of("duy nhất")))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_OPTIONS"));
        }

        @Test
        @DisplayName("Tạo poll câu hỏi rỗng → 400 VALIDATION_FAILED")
        void create_blankQuestion_returns400() throws Exception {
            // FR-002
            String callId = activeDmCall();

            mvc.perform(post("/api/calls/" + callId + "/polls")
                            .header("Authorization", "Bearer " + hostToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "question", "  ", "type", "single",
                                    "options", List.of("a", "b")))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{callId}/polls/{pollId}/vote — Bỏ phiếu")
    class Vote {

        @Test
        @DisplayName("Participant bỏ phiếu single hợp lệ → 200 + voteCount phương án đã chọn = 1 + myVote")
        void vote_validSingle_incrementsCountAndSetsMyVote() throws Exception {
            // FR-003
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("9h", "14h"));
            String pollId = poll.path("id").asText();
            String optionId = poll.path("options").get(0).path("optionId").asText();

            String resp = mvc.perform(post("/api/calls/" + callId + "/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + guestToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(optionId)))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);

            JsonNode view = json.readTree(resp);
            assertThat(view.path("options").get(0).path("voteCount").asInt()).isEqualTo(1);
            assertThat(view.path("myVote").get(0).asText()).isEqualTo(optionId);
        }

        @Test
        @DisplayName("Bỏ phiếu lần thứ hai → 409 ALREADY_VOTED (khoá sau submit)")
        void vote_secondTime_returns409() throws Exception {
            // FR-004
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("9h", "14h"));
            String pollId = poll.path("id").asText();
            String opt0 = poll.path("options").get(0).path("optionId").asText();
            String opt1 = poll.path("options").get(1).path("optionId").asText();

            vote(callId, pollId, guestToken, List.of(opt0)).andExpect(status().isOk());

            vote(callId, pollId, guestToken, List.of(opt1))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("ALREADY_VOTED"));
        }

        @Test
        @DisplayName("Bỏ phiếu sau khi poll đã đóng → 409 POLL_CLOSED")
        void vote_afterClose_returns409() throws Exception {
            // FR-006
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("9h", "14h"));
            String pollId = poll.path("id").asText();
            String opt0 = poll.path("options").get(0).path("optionId").asText();
            mvc.perform(post("/api/calls/" + callId + "/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + hostToken))
                    .andExpect(status().isOk());

            vote(callId, pollId, guestToken, List.of(opt0))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("POLL_CLOSED"));
        }

        @Test
        @DisplayName("Poll single nhưng chọn 2 phương án → 400 SINGLE_CHOICE_ONLY")
        void vote_singlePollMultipleOptions_returns400() throws Exception {
            // FR-003
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("9h", "14h"));
            String pollId = poll.path("id").asText();
            String opt0 = poll.path("options").get(0).path("optionId").asText();
            String opt1 = poll.path("options").get(1).path("optionId").asText();

            vote(callId, pollId, guestToken, List.of(opt0, opt1))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("SINGLE_CHOICE_ONLY"));
        }

        private org.springframework.test.web.servlet.ResultActions vote(
                String callId, String pollId, String token, List<String> optionIds) throws Exception {
            return mvc.perform(post("/api/calls/" + callId + "/polls/" + pollId + "/vote")
                    .header("Authorization", "Bearer " + token)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(json.writeValueAsString(Map.of("optionIds", optionIds))));
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{callId}/polls/{pollId}/close — Đóng bình chọn")
    class Close {

        @Test
        @DisplayName("Host đóng poll → 200 closed=true; GET polls không còn activePoll")
        void close_byHost_marksClosedAndClearsActive() throws Exception {
            // FR-006
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("a", "b"));
            String pollId = poll.path("id").asText();

            mvc.perform(post("/api/calls/" + callId + "/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + hostToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.closed").value(true));

            mvc.perform(get("/api/calls/" + callId + "/polls")
                            .header("Authorization", "Bearer " + hostToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.activePoll").doesNotExist());
        }

        @Test
        @DisplayName("Người không phải host đóng poll → 403 NOT_HOST")
        void close_byNonHost_returns403() throws Exception {
            // FR-014
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("a", "b"));
            String pollId = poll.path("id").asText();

            mvc.perform(post("/api/calls/" + callId + "/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + guestToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_HOST"));
        }
    }

    @Nested
    @DisplayName("Tự đóng khi cuộc gọi kết thúc")
    class AutoCloseOnCallEnd {

        @Test
        @DisplayName("Poll còn mở khi mọi người rời cuộc gọi → poll tự đóng (R4/FR-008)")
        void openPoll_autoClosesWhenCallEnds() throws Exception {
            // FR-008
            String callId = activeDmCall();
            JsonNode poll = createPoll(callId, hostToken, "single", List.of("a", "b"));
            String pollId = poll.path("id").asText();

            // mọi người rời → cuộc gọi kết thúc
            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + guestToken))
                    .andExpect(status().isNoContent());
            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + hostToken))
                    .andExpect(status().isNoContent());

            assertThat(pollRepo.findById(pollId).orElseThrow().isClosed())
                    .as("poll đang mở phải tự đóng khi cuộc gọi kết thúc").isTrue();
        }
    }
}
