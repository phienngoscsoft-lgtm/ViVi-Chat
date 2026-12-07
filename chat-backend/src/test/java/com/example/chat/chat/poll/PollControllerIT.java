package com.example.chat.chat.poll;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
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
@DisplayName("PollController — Bình chọn")
class PollControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private PollRepository pollRepo;
    @Autowired private PollOptionRepository optionRepo;
    @Autowired private PollVoteRepository voteRepo;
    @Autowired private com.example.chat.chat.message.MessagePurgeService purgeService;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String aliceToken;
    private String bobToken;
    private String carolToken;

    @BeforeEach
    void setUp() {
        voteRepo.deleteAll();
        optionRepo.deleteAll();
        pollRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var carol = saveUser("carol", "Carol");
        aliceId = alice.getId();
        bobId = bob.getId();
        carolId = carol.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");
        carolToken = jwt.issue(carolId, "carol");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    /** Tạo poll DM alice→bob qua API, trả về JsonNode payload (chứa poll.id, poll.options). */
    private JsonNode createDmPoll(boolean allowMultiple) throws Exception {
        var body = Map.of(
                "peerId", bobId,
                "question", "Ăn trưa ở đâu?",
                "options", List.of("Cơm gà", "Bún bò", "Phở"),
                "allowMultiple", allowMultiple
        );
        String resp = mvc.perform(post("/api/polls")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        return json.readTree(resp);
    }

    private String optionId(JsonNode payload, int index) {
        return payload.path("poll").path("options").get(index).path("id").asText();
    }

    private void vote(String token, String pollId, List<String> optionIds, int expectStatus) throws Exception {
        var res = mvc.perform(post("/api/polls/" + pollId + "/vote")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("optionIds", optionIds))))
                .andReturn();
        assertThat(res.getResponse().getStatus()).isEqualTo(expectStatus);
    }

    @Nested
    @DisplayName("POST /api/polls — Tạo bình chọn")
    class Create {

        @Test
        @DisplayName("Tạo hợp lệ → 200 + contentType=poll + 3 phương án + lưu DB")
        void create_valid_returnsPollMessage() throws Exception {
            JsonNode payload = createDmPoll(false);

            assertThat(payload.path("contentType").asText()).isEqualTo("poll");
            assertThat(payload.path("poll").path("question").asText()).isEqualTo("Ăn trưa ở đâu?");
            assertThat(payload.path("poll").path("options").size()).isEqualTo(3);
            assertThat(payload.path("poll").path("closed").asBoolean()).isFalse();
            assertThat(pollRepo.count()).isEqualTo(1);
            assertThat(optionRepo.count()).isEqualTo(3);
            assertThat(messageRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Payload thẻ bình chọn kèm senderName = tên người tạo (thông báo không lộ userId)")
        void create_payloadIncludesSenderDisplayName() throws Exception {
            // given/when — Alice (display name "Alice") tạo bình chọn
            JsonNode payload = createDmPoll(false);

            // then — thiếu senderName thì client rơi về userId thô và thông báo
            // nhóm hiện "u_01K…: [Bình chọn]".
            assertThat(payload.path("senderName").asText()).isEqualTo("Alice");
        }

        @Test
        @DisplayName("Chỉ 1 phương án → 400 VALIDATION_FAILED (cần ≥2)")
        void create_tooFewOptions_returns400() throws Exception {
            var body = Map.of(
                    "peerId", bobId,
                    "question", "Chọn gì?",
                    "options", List.of("Duy nhất"),
                    "allowMultiple", false
            );
            mvc.perform(post("/api/polls")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest());
        }
    }

    @Nested
    @DisplayName("POST /api/polls/{id}/vote — Bỏ phiếu")
    class Vote {

        @Test
        @DisplayName("Bỏ phiếu 1 phương án → voteCount=1, totalVoters=1")
        void vote_single_countsOne() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();
            String opt0 = optionId(payload, 0);

            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(opt0)))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            JsonNode poll = json.readTree(resp);
            assertThat(poll.path("totalVoters").asInt()).isEqualTo(1);
            assertThat(poll.path("options").get(0).path("voteCount").asInt()).isEqualTo(1);
            assertThat(poll.path("options").get(0).path("voterIds").get(0).asText()).isEqualTo(bobId);
        }

        @Test
        @DisplayName("Đổi phiếu → phiếu cũ bị thay, tổng người vote vẫn là 1")
        void vote_change_replacesPreviousVote() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();
            vote(bobToken, pollId, List.of(optionId(payload, 0)), 200);

            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(optionId(payload, 1))))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            JsonNode poll = json.readTree(resp);
            assertThat(poll.path("totalVoters").asInt()).isEqualTo(1);
            assertThat(poll.path("options").get(0).path("voteCount").asInt()).isEqualTo(0);
            assertThat(poll.path("options").get(1).path("voteCount").asInt()).isEqualTo(1);
        }

        @Test
        @DisplayName("Poll single-choice gửi 2 phương án → 400 SINGLE_CHOICE_ONLY")
        void vote_singleChoiceMultipleOptions_returns400() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();

            mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "optionIds", List.of(optionId(payload, 0), optionId(payload, 1))))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("SINGLE_CHOICE_ONLY"));
        }

        @Test
        @DisplayName("Poll multi-choice chọn 2 phương án → cả 2 đều được ghi nhận")
        void vote_multiChoice_countsBoth() throws Exception {
            JsonNode payload = createDmPoll(true);
            String pollId = payload.path("poll").path("id").asText();

            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "optionIds", List.of(optionId(payload, 0), optionId(payload, 1))))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            JsonNode poll = json.readTree(resp);
            assertThat(poll.path("totalVoters").asInt()).isEqualTo(1);
            assertThat(poll.path("options").get(0).path("voteCount").asInt()).isEqualTo(1);
            assertThat(poll.path("options").get(1).path("voteCount").asInt()).isEqualTo(1);
        }

        @Test
        @DisplayName("2 user cùng chọn 1 phương án → voteCount=2, totalVoters=2")
        void vote_twoUsersSameOption_countsTwo() throws Exception {
            // given — poll DM alice↔bob, cả hai đều là thành viên
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();
            String opt0 = optionId(payload, 0);

            // when — bob vote opt0, rồi alice vote cùng opt0
            vote(bobToken, pollId, List.of(opt0), 200);
            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(opt0)))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            // then — phiếu của 2 user phải cộng dồn
            JsonNode poll = json.readTree(resp);
            assertThat(poll.path("totalVoters").asInt()).isEqualTo(2);
            assertThat(poll.path("options").get(0).path("voteCount").asInt()).isEqualTo(2);
        }

        @Test
        @DisplayName("Multi-choice: thêm phương án thứ 2 (giữ phương án cũ) → cả 2 được ghi nhận")
        void vote_multiChoiceAddSecondKeepingFirst_countsBoth() throws Exception {
            // given — poll multi-choice, bob đã chọn opt0
            JsonNode payload = createDmPoll(true);
            String pollId = payload.path("poll").path("id").asText();
            String opt0 = optionId(payload, 0);
            String opt1 = optionId(payload, 1);
            vote(bobToken, pollId, List.of(opt0), 200);

            // when — bob bổ sung opt1 nhưng vẫn giữ opt0 (gửi lại cả opt0)
            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(opt0, opt1)))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            // then — không được ném lỗi trùng khoá; cả 2 phương án đều có phiếu
            JsonNode poll = json.readTree(resp);
            assertThat(poll.path("options").get(0).path("voteCount").asInt()).isEqualTo(1);
            assertThat(poll.path("options").get(1).path("voteCount").asInt()).isEqualTo(1);
        }

        @Test
        @DisplayName("Người ngoài hội thoại bỏ phiếu → 403 NOT_A_MEMBER")
        void vote_nonMember_returns403() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();

            mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + carolToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(optionId(payload, 0))))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        @Test
        @DisplayName("Bỏ phiếu sau khi poll đã đóng → 400 POLL_CLOSED")
        void vote_afterClosed_returns400() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();
            mvc.perform(post("/api/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(optionId(payload, 0))))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("POLL_CLOSED"));
        }
    }

    /**
     * Tạo poll trong nhóm 3 thành viên (alice tạo, alice+bob+carol là member) để
     * kiểm thứ tự nhiều người bỏ phiếu — DM chỉ có 2 người nên không đủ.
     */
    private JsonNode createRoomPoll() throws Exception {
        var room = conversationRepo.save(new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                "room", null, "Nhóm bình chọn", aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(room.getId(), bobId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(room.getId(), carolId, "member", Instant.now()));

        var body = Map.of(
                "conversationId", room.getId(),
                "question", "Ăn trưa ở đâu?",
                "options", List.of("Cơm gà", "Bún bò", "Phở"),
                "allowMultiple", false
        );
        String resp = mvc.perform(post("/api/polls")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        return json.readTree(resp);
    }

    /** Danh sách voterIds của phương án thứ [index] trong payload PollRef. */
    private List<String> voterIdsOf(JsonNode pollRef, int index) {
        var ids = new java.util.ArrayList<String>();
        pollRef.path("options").get(index).path("voterIds").forEach(n -> ids.add(n.asText()));
        return ids;
    }

    @Nested
    @DisplayName("Thứ tự người bỏ phiếu trong voterIds")
    class VoterOrder {

        // FR-007a: voterIds sắp theo thời điểm bỏ phiếu tăng dần — màn "Chi tiết
        // bình chọn" liệt kê người theo đúng thứ tự này.
        @Test
        @DisplayName("Ba người bỏ phiếu lần lượt cho cùng một phương án → voterIds đúng thứ tự bỏ phiếu")
        void voterIds_threeVotersSameOption_orderedByVoteTime() throws Exception {
            // given — poll nhóm, cả 3 thành viên cùng chọn phương án đầu
            JsonNode payload = createRoomPoll();
            String pollId = payload.path("poll").path("id").asText();
            String opt0 = optionId(payload, 0);

            // when — thứ tự bỏ phiếu: carol → alice → bob
            vote(carolToken, pollId, List.of(opt0), 200);
            vote(aliceToken, pollId, List.of(opt0), 200);
            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(opt0)))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            // then — đúng thứ tự bỏ phiếu, không phải thứ tự ngẫu nhiên của DB
            assertThat(voterIdsOf(json.readTree(resp), 0))
                    .as("voterIds phải theo thứ tự bỏ phiếu carol → alice → bob")
                    .containsExactly(carolId, aliceId, bobId);
        }

        // FR-007a / SC-005: thứ tự phải ổn định giữa các lần đọc, kể cả sau khi
        // có người khác ghi phiếu (UPDATE trên bảng poll_votes vốn có thể làm
        // Postgres trả về thứ tự khác nếu không có ORDER BY).
        @Test
        @DisplayName("Người khác đổi phiếu sang phương án khác → thứ tự nhóm cũ không đổi")
        void voterIds_afterAnotherUserChangesVote_orderUnchanged() throws Exception {
            // given — carol rồi alice cùng chọn phương án đầu, bob chọn phương án hai
            JsonNode payload = createRoomPoll();
            String pollId = payload.path("poll").path("id").asText();
            String opt0 = optionId(payload, 0);
            String opt1 = optionId(payload, 1);
            vote(carolToken, pollId, List.of(opt0), 200);
            vote(aliceToken, pollId, List.of(opt0), 200);
            vote(bobToken, pollId, List.of(opt1), 200);

            // when — bob đổi phiếu từ phương án hai sang phương án ba
            String resp = mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(optionId(payload, 2))))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            // then — nhóm của phương án đầu giữ nguyên thứ tự carol → alice
            assertThat(voterIdsOf(json.readTree(resp), 0))
                    .as("thay đổi phiếu của người khác không được xáo trộn nhóm đã có")
                    .containsExactly(carolId, aliceId);
        }
    }

    @Nested
    @DisplayName("POST /api/polls/{id}/close — Đóng bình chọn")
    class Close {

        @Test
        @DisplayName("Người tạo đóng → 200 + closed=true")
        void close_byCreator_setsClosed() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();

            mvc.perform(post("/api/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.closed").value(true));

            assertThat(pollRepo.findById(pollId).orElseThrow().isClosed()).isTrue();
        }

        @Test
        @DisplayName("SEC-12: Người tạo đã bị đá khỏi nhóm đóng bình chọn → 403 NOT_A_MEMBER, bình chọn vẫn mở")
        void close_byCreatorKickedFromRoom_returns403() throws Exception {
            // given — nhóm alice (trưởng nhóm) + bob; bob tạo bình chọn rồi bị đá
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
                    "question", "Bob hỏi",
                    "options", List.of("A", "B"),
                    "allowMultiple", false
            );
            String resp = mvc.perform(post("/api/polls")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
            String pollId = json.readTree(resp).path("poll").path("id").asText();
            memberRepo.deleteById(new ConversationMemberEntity.Key(room.getId(), bobId));

            // when / then
            mvc.perform(post("/api/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(pollRepo.findById(pollId).orElseThrow().isClosed()).isFalse();
        }

        @Test
        @DisplayName("Người không phải người tạo (DM) đóng → 403 ACTION_FORBIDDEN")
        void close_byNonCreator_returns403() throws Exception {
            JsonNode payload = createDmPoll(false);
            String pollId = payload.path("poll").path("id").asText();

            mvc.perform(post("/api/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACTION_FORBIDDEN"));

            assertThat(pollRepo.findById(pollId).orElseThrow().isClosed()).isFalse();
        }
    }

    @Nested
    @DisplayName("GET /api/polls — Bảng tin hội thoại")
    class Board {

        @Test
        @DisplayName("Ẩn tin bình chọn ở phía tôi → bảng tin VẪN hiện bình chọn (trạng thái chung của hội thoại)")
        // Cùng lý lẽ với danh sách ghim (025/FR-010a): người khác đang bỏ phiếu
        // trong đó, lọc riêng cho một người sẽ làm hai bên thấy hai bảng tin khác nhau.
        void hiddenPollMessage_stillListedOnBoard() throws Exception {
            // given — Alice tạo bình chọn rồi xoá tin đó ở phía mình
            JsonNode payload = createDmPoll(false);
            String messageId = payload.path("id").asText();
            mvc.perform(post("/api/chat/messages/" + messageId + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // then — bảng tin của Alice vẫn còn bình chọn, và Bob cũng vậy
            mvc.perform(get("/api/polls").param("peerId", bobId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(1));
            mvc.perform(get("/api/polls").param("peerId", aliceId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(1));
        }

        @Test
        @DisplayName("Tin bình chọn bị xoá cứng → poll + phương án + phiếu bầu bị dọn theo")
        // Poll gắn tin qua metadata.poll_id, không có FK — không dọn thì bảng tin
        // còn hiện một bình chọn không mở được nữa.
        void purgingPollMessage_removesPollData() throws Exception {
            JsonNode payload = createDmPoll(false);
            String messageId = payload.path("id").asText();
            String pollId = payload.path("poll").path("id").asText();
            vote(bobToken, pollId, List.of(optionId(payload, 0)), 200);
            assertThat(voteRepo.findByPollIdOrderByCreatedAtAscUserIdAsc(pollId)).hasSize(1);

            var msg = messageRepo.jdbcFindById(messageId).orElseThrow();
            purgeService.purge(messageId, msg.getCreatedAt());

            assertThat(pollRepo.findById(pollId)).isEmpty();
            assertThat(optionRepo.findByPollIdOrderByPositionAsc(pollId)).isEmpty();
            assertThat(voteRepo.findByPollIdOrderByCreatedAtAscUserIdAsc(pollId)).isEmpty();
        }
    }
}
