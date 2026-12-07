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
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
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
@DisplayName("CallQuestionController — Hỏi–Đáp trong cuộc gọi (022)")
class CallQuestionControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private CallRepository callRepo;
    @Autowired private CallParticipantRepository participantRepo;
    @Autowired private OutboxEventRepository outboxRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String hostId;
    private String guestId;
    private String outsiderId;
    private String hostToken;
    private String guestToken;
    private String outsiderToken;

    @BeforeEach
    void setUp() {
        participantRepo.deleteAll();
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

    private JsonNode ask(String callId, String token, String text) throws Exception {
        String resp = mvc.perform(post("/api/calls/" + callId + "/questions")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("text", text))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return json.readTree(resp);
    }

    private ResultActions upvote(String callId, String questionId, String token, boolean up)
            throws Exception {
        return mvc.perform(post("/api/calls/" + callId + "/questions/" + questionId + "/upvote")
                .header("Authorization", "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("up", up))));
    }

    @Nested
    @DisplayName("POST /api/calls/{callId}/questions — Đặt câu hỏi")
    class Ask {

        @Test
        @DisplayName("Participant gửi câu hỏi hợp lệ → 200 + câu hỏi có trong danh sách")
        void ask_valid_appearsInList() throws Exception {
            // FR-009, FR-011
            String callId = activeDmCall();

            JsonNode q = ask(callId, guestToken, "Slide 3 lấy số liệu ở đâu?");
            assertThat(q.path("text").asText()).isEqualTo("Slide 3 lấy số liệu ở đâu?");
            assertThat(q.path("answered").asBoolean()).isFalse();

            mvc.perform(get("/api/calls/" + callId + "/questions")
                            .header("Authorization", "Bearer " + hostToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.questions[0].text").value("Slide 3 lấy số liệu ở đâu?"));
        }

        @Test
        @DisplayName("Gửi câu hỏi rỗng → 400 VALIDATION_FAILED")
        void ask_blank_returns400() throws Exception {
            // FR-010
            String callId = activeDmCall();

            mvc.perform(post("/api/calls/" + callId + "/questions")
                            .header("Authorization", "Bearer " + guestToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("text", "   "))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Người không ở trong cuộc gọi gửi câu hỏi → 403 NOT_IN_CALL")
        void ask_byOutsider_returns403() throws Exception {
            // FR-009
            String callId = activeDmCall();

            mvc.perform(post("/api/calls/" + callId + "/questions")
                            .header("Authorization", "Bearer " + outsiderToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("text", "Xin chào?"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_IN_CALL"));
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{callId}/questions/{id}/answer — Đánh dấu đã trả lời")
    class Answer {

        @Test
        @DisplayName("Host đánh dấu đã trả lời → 200 answered=true")
        void answer_byHost_marksAnswered() throws Exception {
            // FR-012
            String callId = activeDmCall();
            String qId = ask(callId, guestToken, "Câu hỏi A?").path("id").asText();

            mvc.perform(post("/api/calls/" + callId + "/questions/" + qId + "/answer")
                            .header("Authorization", "Bearer " + hostToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("answered", true))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.answered").value(true));
        }

        @Test
        @DisplayName("Người không phải host đánh dấu đã trả lời → 403 NOT_HOST")
        void answer_byNonHost_returns403() throws Exception {
            // FR-014
            String callId = activeDmCall();
            String qId = ask(callId, guestToken, "Câu hỏi A?").path("id").asText();

            mvc.perform(post("/api/calls/" + callId + "/questions/" + qId + "/answer")
                            .header("Authorization", "Bearer " + guestToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("answered", true))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_HOST"));
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{callId}/questions/{id}/upvote — Upvote")
    class Upvote {

        @Test
        @DisplayName("Upvote → count=1, upvotedByMe=true; upvote lại không tăng; rút lại về 0")
        void upvote_isIdempotentAndRetractable() throws Exception {
            // FR-013a
            String callId = activeDmCall();
            String qId = ask(callId, guestToken, "Câu hỏi cần ưu tiên?").path("id").asText();

            upvote(callId, qId, guestToken, true)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.upvoteCount").value(1))
                    .andExpect(jsonPath("$.upvotedByMe").value(true));

            // upvote lại (idempotent) → vẫn 1
            upvote(callId, qId, guestToken, true)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.upvoteCount").value(1));

            // rút lại → 0
            upvote(callId, qId, guestToken, false)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.upvoteCount").value(0))
                    .andExpect(jsonPath("$.upvotedByMe").value(false));
        }

        @Test
        @DisplayName("GET questions xếp câu nhiều upvote lên trước (FR-013b)")
        void list_ordersByUpvoteDesc() throws Exception {
            // FR-013b
            String callId = activeDmCall();
            ask(callId, guestToken, "Câu ít quan tâm");
            String hotId = ask(callId, guestToken, "Câu được quan tâm").path("id").asText();

            // hai participant upvote câu "hot"
            upvote(callId, hotId, hostToken, true).andExpect(status().isOk());
            upvote(callId, hotId, guestToken, true).andExpect(status().isOk());

            mvc.perform(get("/api/calls/" + callId + "/questions")
                            .header("Authorization", "Bearer " + hostToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.questions[0].text").value("Câu được quan tâm"))
                    .andExpect(jsonPath("$.questions[0].upvoteCount").value(2));
        }
    }
}
