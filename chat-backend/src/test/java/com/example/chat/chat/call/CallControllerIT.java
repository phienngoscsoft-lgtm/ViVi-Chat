package com.example.chat.chat.call;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.outbox.OutboxEventRepository;
import com.example.chat.livekit.LivekitRoomClient;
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
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("CallController — Vòng đời cuộc gọi (017)")
class CallControllerIT {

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
    @Autowired private CallRingTimeoutJob timeoutJob;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private LivekitRoomClient livekitRoomClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String aliceToken;
    private String bobToken;
    private String carolToken;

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

    /** Tạo cuộc gọi thoại DM caller→peer qua API, expect 200, trả JoinInfo JSON. */
    private JsonNode createDmCall(String callerToken, String peerId) throws Exception {
        String resp = mvc.perform(post("/api/calls")
                        .header("Authorization", "Bearer " + callerToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("peerId", peerId, "mediaType", "audio"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return json.readTree(resp);
    }

    private String callIdOf(JsonNode joinInfo) {
        return joinInfo.path("call").path("id").asText();
    }

    /** Chấp nhận cuộc gọi qua API, expect 200. */
    private void accept(String callId, String token) throws Exception {
        mvc.perform(post("/api/calls/" + callId + "/accept")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
    }

    @Nested
    @DisplayName("POST /api/calls — Bắt đầu cuộc gọi")
    class Create {

        @Test
        @DisplayName("Gọi thoại DM hợp lệ → 200 + JoinInfo (token, url) + call RINGING + invite tới kênh system của callee")
        void create_validDmCall_returnsJoinInfoAndRings() throws Exception {
            // FR-001, FR-002
            JsonNode joinInfo = createDmCall(aliceToken, bobId);

            assertThat(joinInfo.path("livekitToken").asText()).isNotBlank();
            assertThat(joinInfo.path("livekitUrl").asText()).isNotBlank();
            assertThat(joinInfo.path("call").path("status").asText()).isEqualTo("ringing");
            assertThat(joinInfo.path("call").path("initiatorId").asText()).isEqualTo(aliceId);

            var call = callRepo.findById(callIdOf(joinInfo)).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_RINGING);

            var invite = outboxRepo.findAll().stream()
                    .filter(e -> e.getChannel().equals("system:" + bobId))
                    .filter(e -> e.getPayload().contains("call.invite"))
                    .findFirst();
            assertThat(invite).as("callee phải nhận call.invite trên kênh cá nhân").isPresent();
        }

        @Test
        @DisplayName("Người ngoài hội thoại gọi theo conversationId → 403 NOT_A_MEMBER")
        void create_byNonMember_returns403() throws Exception {
            // FR-017: người ngoài không tạo/tham gia được cuộc gọi
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String conversationId = callRepo.findById(callIdOf(joinInfo))
                    .orElseThrow().getConversationId();

            mvc.perform(post("/api/calls")
                            .header("Authorization", "Bearer " + carolToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "conversationId", conversationId, "mediaType", "audio"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        @Test
        @DisplayName("Người gọi đang bận cuộc khác → 409 CALLER_BUSY")
        void create_callerBusy_returns409() throws Exception {
            // FR-008: một người tối đa một cuộc gọi
            createDmCall(aliceToken, bobId);

            mvc.perform(post("/api/calls")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("peerId", carolId, "mediaType", "audio"))))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("CALLER_BUSY"));
        }

        @Test
        @DisplayName("Gọi 1-1 khi người kia đang bận → 409 CALLEE_BUSY + ghi cuộc gọi nhỡ (busy) vào luồng chat")
        void create_calleeBusy_returns409AndRecordsMissedCall() throws Exception {
            // FR-008: báo máy bận cho người gọi và ghi nhỡ cho người được gọi
            // given — bob đang trong cuộc gọi với carol
            JsonNode bobCall = createDmCall(bobToken, carolId);
            mvc.perform(post("/api/calls/" + callIdOf(bobCall) + "/accept")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk());

            // when — alice gọi bob
            mvc.perform(post("/api/calls")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("peerId", bobId, "mediaType", "audio"))))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("CALLEE_BUSY"));

            // then — cuộc gọi busy được ghi lại + đúng 1 tin nhắn call (SC-004)
            var busyCall = callRepo.findAll().stream()
                    .filter(c -> CallEntity.OUTCOME_BUSY.equals(c.getOutcome()))
                    .findFirst();
            assertThat(busyCall).isPresent();
            assertThat(busyCall.get().getMessageId()).isNotNull();
            var message = messageRepo.jdbcFindById(busyCall.get().getMessageId()).orElseThrow();
            assertThat(message.getContentType()).isEqualTo(MessageContentType.CALL);
        }

        @Test
        @DisplayName("Hội thoại đã có cuộc gọi sống → POST trả JoinInfo của cuộc hiện có (không tạo cuộc thứ hai)")
        void create_whenLiveCallExists_joinsExistingCall() throws Exception {
            // Edge case: hai người bấm gọi gần đồng thời
            JsonNode first = createDmCall(aliceToken, bobId);
            JsonNode second = createDmCall(bobToken, aliceId);

            assertThat(callIdOf(second)).isEqualTo(callIdOf(first));
            assertThat(callRepo.count()).isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{id}/accept — Chấp nhận")
    class Accept {

        @Test
        @DisplayName("Callee chấp nhận → 200 + JoinInfo + call ACTIVE + answeredAt được set")
        void accept_byCallee_activatesCall() throws Exception {
            // FR-003
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);

            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.livekitToken").isNotEmpty())
                    .andExpect(jsonPath("$.call.status").value("active"));

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getAnsweredAt()).as("answeredAt là mốc tính thời lượng").isNotNull();
        }

        @Test
        @DisplayName("Chấp nhận cuộc gọi đã kết thúc → 410 CALL_ENDED")
        void accept_endedCall_returns410() throws Exception {
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);
            mvc.perform(post("/api/calls/" + callId + "/cancel")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isGone())
                    .andExpect(jsonPath("$.error").value("CALL_ENDED"));
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{id}/decline — Từ chối")
    class Decline {

        @Test
        @DisplayName("Callee từ chối cuộc gọi 1-1 → 204 + call ENDED(declined) + đúng 1 tin nhắn call")
        void decline_dmCall_endsWithDeclinedAndOneMessage() throws Exception {
            // FR-003, FR-007, SC-004
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);

            mvc.perform(post("/api/calls/" + callId + "/decline")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ENDED);
            assertThat(call.getOutcome()).isEqualTo(CallEntity.OUTCOME_DECLINED);
            assertThat(call.getMessageId()).isNotNull();
            long callMessages = messageRepo.findAll().stream()
                    .filter(m -> MessageContentType.CALL.equals(m.getContentType()))
                    .count();
            assertThat(callMessages).as("đúng một tin nhắn call cho một cuộc gọi").isEqualTo(1);
        }

        @Test
        @DisplayName("Người đã tham gia gửi decline → bỏ qua, cuộc gọi vẫn sống")
        void decline_byAlreadyJoinedParticipant_isIgnored() throws Exception {
            // UI cuộc gọi native của Android phát sự kiện decline mỗi khi app dọn
            // thông báo — kể cả ngay sau khi người dùng vừa bấm nghe. Nếu hạ trạng
            // thái người đang đàm thoại xuống declined thì số người tham gia tụt
            // còn 1 và cuộc gọi 1-1 bị chốt kết thúc ngay sau khi nghe máy.
            // given — alice gọi bob, bob đã nghe máy
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk());

            // when — decline "giả" tới sau khi đã tham gia
            mvc.perform(post("/api/calls/" + callId + "/decline")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            // then
            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus())
                    .as("cuộc gọi phải còn sống").isEqualTo(CallEntity.STATUS_ACTIVE);
            var participant = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, bobId)).orElseThrow();
            assertThat(participant.getState())
                    .as("người đang đàm thoại giữ nguyên trạng thái joined")
                    .isEqualTo(CallParticipantEntity.STATE_JOINED);
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{id}/cancel — Người gọi hủy")
    class Cancel {

        @Test
        @DisplayName("Người không phải người gọi bấm hủy → 403 NOT_INITIATOR")
        void cancel_byNonInitiator_returns403() throws Exception {
            // FR-004: chỉ người gọi được hủy
            JsonNode joinInfo = createDmCall(aliceToken, bobId);

            mvc.perform(post("/api/calls/" + callIdOf(joinInfo) + "/cancel")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_INITIATOR"));
        }

        @Test
        @DisplayName("Người gọi hủy khi đang đổ chuông → 204 + ENDED(cancelled) + có tin nhắn call")
        void cancel_byInitiator_endsWithCancelled() throws Exception {
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);

            mvc.perform(post("/api/calls/" + callId + "/cancel")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getOutcome()).isEqualTo(CallEntity.OUTCOME_CANCELLED);
            assertThat(call.getMessageId()).isNotNull();
        }

        @Test
        @DisplayName("Cuộc gọi kết thúc → đóng LiveKit room để người còn trong phòng bị ngắt")
        void endCall_closesLivekitRoom() throws Exception {
            // Người không nhận được call.status (mất kết nối realtime) sẽ kẹt màn
            // hình gọi vĩnh viễn nếu room còn sống — room KHÔNG tự đóng theo
            // empty_timeout vì họ vẫn đang ở trong đó.
            // given — alice gọi bob, bob nghe máy
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk());

            // when — bob rời, cuộc gọi 1-1 kết thúc
            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            // then
            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.isLive()).isFalse();
            verify(livekitRoomClient).deleteRoom(call.livekitRoomName());
        }
    }

    @Nested
    @DisplayName("POST /api/calls/{id}/invite — Mời thêm người (mô hình Zalo)")
    class Invite {

        @Test
        @DisplayName("Người trong cuộc gọi mời khách ngoài DM → khách nhận call.invite và tham gia được (không cần là thành viên hội thoại)")
        void invite_guestOutsideDm_canJoin() throws Exception {
            // given — alice gọi bob, bob nghe máy (cuộc gọi 1-1 ACTIVE)
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            outboxRepo.deleteAll(); // chỉ soi event của lần mời

            // when — alice mời carol (carol KHÔNG phải thành viên DM alice-bob)
            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(carolId)))))
                    .andExpect(status().isNoContent());

            // then — carol nhận call.invite trên kênh cá nhân (kéo theo cả push)
            boolean invited = outboxRepo.findAll().stream().anyMatch(e ->
                    e.getChannel().equals("system:" + carolId)
                            && e.getPayload().contains("call.invite"));
            assertThat(invited).as("khách được mời phải nhận call.invite").isTrue();

            // và carol join được nhờ có bản ghi participant (quyền tách khỏi membership)
            accept(callId, carolToken);
            long joined = participantRepo.countByKeyCallIdAndState(
                    callId, CallParticipantEntity.STATE_JOINED);
            assertThat(joined).as("đủ 3 người đang trong cuộc gọi").isEqualTo(3);
        }

        @Test
        @DisplayName("SEC-18: Một lượt mời nhiều hơn số người tối đa của cuộc gọi → 400 TOO_MANY_INVITEES, không ai bị đổ chuông")
        void invite_moreThanMaxParticipants_returns400() throws Exception {
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            outboxRepo.deleteAll();
            var tooManyInvitees = java.util.stream.IntStream.rangeClosed(1, 50)
                    .mapToObj(i -> "u_khach_" + i).toList();

            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("userIds", tooManyInvitees))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("TOO_MANY_INVITEES"));

            assertThat(outboxRepo.findAll())
                    .noneMatch(e -> e.getPayload().contains("call.invite"));
        }

        @Test
        @DisplayName("SEC-18: Mời tài khoản đã bị khoá → bỏ qua, không gửi call.invite")
        void invite_deactivatedUser_isSkipped() throws Exception {
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            outboxRepo.deleteAll();
            var carol = userJpa.findById(carolId).orElseThrow();
            carol.setDeactivatedAt(Instant.now());
            userJpa.save(carol);

            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(carolId)))))
                    .andExpect(status().isNoContent());

            assertThat(outboxRepo.findAll())
                    .as("tài khoản đã khoá không được đổ chuông")
                    .noneMatch(e -> e.getChannel().equals("system:" + carolId));
        }

        @Test
        @DisplayName("Người không ở trong cuộc gọi bấm mời → 403 NOT_IN_CALL")
        void invite_byNonParticipant_returns403() throws Exception {
            String callId = callIdOf(createDmCall(aliceToken, bobId));

            // carol chưa hề ở trong cuộc gọi alice-bob
            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + carolToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(bobId)))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_IN_CALL"));
        }

        @Test
        @DisplayName("Cuộc gọi 1-1 sau khi mời thêm khách → thành nhóm ad-hoc: một người rời, cuộc gọi tiếp tục")
        void invite_upgradesDmToGroup_survivesOneLeave() throws Exception {
            // given — cuộc gọi 1-1 alice-bob đã ACTIVE, rồi mời carol vào → 3 người
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(carolId)))))
                    .andExpect(status().isNoContent());
            accept(callId, carolToken);

            // when — bob rời (nếu còn coi là 1-1 thì cuộc gọi sẽ tự kết thúc)
            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            // then — vẫn còn alice + carol nên cuộc gọi tiếp tục ACTIVE
            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ACTIVE);
        }

        @Test
        @DisplayName("Mời người đang bận cuộc gọi khác → KHÔNG gửi call.invite và không tạo participant")
        void invite_busyGuest_skippedNoInvite() throws Exception {
            // given — alice-bob ACTIVE; carol đang bận trong cuộc gọi carol-dave
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            var dave = saveUser("dave", "Dave");
            String daveToken = jwt.issue(dave.getId(), "dave");
            String otherCall = callIdOf(createDmCall(carolToken, dave.getId()));
            accept(otherCall, daveToken); // carol JOINED → busy
            outboxRepo.deleteAll();

            // when — alice mời carol đang bận
            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(carolId)))))
                    .andExpect(status().isNoContent());

            // then — carol KHÔNG nhận call.invite của cuộc gọi alice-bob...
            boolean invited = outboxRepo.findAll().stream().anyMatch(e ->
                    e.getChannel().equals("system:" + carolId)
                            && e.getPayload().contains("call.invite"));
            assertThat(invited).as("người đang bận không được mời/không bị push").isFalse();
            // ...và không bị thêm làm participant của cuộc gọi alice-bob
            assertThat(participantRepo.findById(
                    new CallParticipantEntity.Key(callId, carolId)))
                    .as("người đang bận không được thêm vào cuộc gọi").isEmpty();
        }

        @Test
        @DisplayName("Khách ngoài hội thoại được mời → nhận call.status trên kênh cá nhân system:{id}")
        void invite_guestReceivesCallStatusOnPersonalChannel() throws Exception {
            // given — alice-bob ACTIVE
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            outboxRepo.deleteAll();

            // when — alice mời carol (không phải thành viên DM alice-bob)
            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(carolId)))))
                    .andExpect(status().isNoContent());

            // then — carol nhận call.status trên kênh cá nhân (đồng bộ số người/kết thúc)
            boolean gotStatus = outboxRepo.findAll().stream().anyMatch(e ->
                    e.getChannel().equals("system:" + carolId)
                            && e.getPayload().contains("call.status"));
            assertThat(gotStatus)
                    .as("khách ngoài hội thoại phải nhận call.status trên kênh cá nhân")
                    .isTrue();
        }

        @Test
        @DisplayName("call.invite khi DM đã thành nhóm ad-hoc (>2 người) → isRoom=true")
        void invite_intoAdHocGroup_marksIsRoomTrue() throws Exception {
            // given — alice-bob ACTIVE (DM 2 người)
            String callId = callIdOf(createDmCall(aliceToken, bobId));
            accept(callId, bobToken);
            outboxRepo.deleteAll();

            // when — mời carol → tổng 3 người: nhóm ad-hoc
            mvc.perform(post("/api/calls/" + callId + "/invite")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("userIds", java.util.List.of(carolId)))))
                    .andExpect(status().isNoContent());

            // then — event call.invite gửi cho carol có isRoom=true
            var inviteEvent = outboxRepo.findAll().stream()
                    .filter(e -> e.getChannel().equals("system:" + carolId))
                    .filter(e -> e.getPayload().contains("call.invite"))
                    .findFirst().orElseThrow();
            assertThat(inviteEvent.getPayload())
                    .as("DM đã mời thêm khách → nhóm ad-hoc, isRoom=true")
                    .contains("\"isRoom\":true");
        }
    }

    @Nested
    @DisplayName("GET /api/calls/active — Cuộc gọi đang sống của hội thoại")
    class Active {

        @Test
        @DisplayName("Thành viên hỏi khi đang có cuộc gọi → 200 + call; sau khi kết thúc → body rỗng")
        void active_reflectsLiveCallLifecycle() throws Exception {
            // FR-013 (nguồn dữ liệu banner)
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);
            String conversationId = callRepo.findById(callId).orElseThrow().getConversationId();

            mvc.perform(get("/api/calls/active")
                            .param("conversationId", conversationId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value(callId));

            mvc.perform(post("/api/calls/" + callId + "/cancel")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            String body = mvc.perform(get("/api/calls/active")
                            .param("conversationId", conversationId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString();
            assertThat(body).as("không còn cuộc gọi sống → body rỗng").isEmpty();
        }

        @Test
        @DisplayName("Người ngoài hội thoại hỏi → 403 NOT_A_MEMBER (không dò được cuộc gọi)")
        void active_byNonMember_returns403() throws Exception {
            // FR-017
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String conversationId = callRepo.findById(callIdOf(joinInfo))
                    .orElseThrow().getConversationId();

            mvc.perform(get("/api/calls/active")
                            .param("conversationId", conversationId)
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isForbidden());
        }
    }

    @Nested
    @DisplayName("GET /api/calls/{id} — Trạng thái cuộc gọi theo id (018)")
    class GetCallById {

        @Test
        @DisplayName("Thành viên hỏi khi đang đổ chuông → 200 status=ringing")
        void get_liveCallByMember_returnsRinging() throws Exception {
            // FR-003/018: client xác minh call còn hiệu lực trước khi đổ chuông từ push
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);

            mvc.perform(get("/api/calls/" + callId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value(callId))
                    .andExpect(jsonPath("$.status").value("ringing"))
                    .andExpect(jsonPath("$.mediaType").value("audio"));
        }

        @Test
        @DisplayName("Cuộc gọi đã kết thúc → vẫn 200 với status=ended + outcome (không phải 404)")
        void get_endedCall_returnsEndedWithOutcome() throws Exception {
            // FR-003/018: push muộn cần biết "đã kết thúc" để không đổ chuông
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);
            mvc.perform(post("/api/calls/" + callId + "/cancel")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            mvc.perform(get("/api/calls/" + callId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.status").value("ended"))
                    .andExpect(jsonPath("$.outcome").value("cancelled"));
        }

        @Test
        @DisplayName("Người ngoài hội thoại hỏi → 403 NOT_A_MEMBER")
        void get_byNonMember_returns403() throws Exception {
            // FR-017/017 áp dụng nguyên cho endpoint đọc trạng thái
            JsonNode joinInfo = createDmCall(aliceToken, bobId);

            mvc.perform(get("/api/calls/" + callIdOf(joinInfo))
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("callId không tồn tại → 404 NOT_FOUND")
        void get_unknownCallId_returns404() throws Exception {
            mvc.perform(get("/api/calls/call_khongtontai")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("Gọi nhóm (US3)")
    class GroupCall {

        /** Tạo phòng alice(admin) + bob + carol qua API, trả roomId. */
        private String createRoom() throws Exception {
            String resp = mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "name", "Nhóm gọi thử",
                                    "memberIds", java.util.List.of(bobId, carolId)))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
            return json.readTree(resp).path("id").asText();
        }

        private JsonNode createGroupCall(String roomId) throws Exception {
            String resp = mvc.perform(post("/api/calls")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "conversationId", roomId, "mediaType", "audio"))))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
            return json.readTree(resp);
        }

        @Test
        @DisplayName("Bắt đầu gọi nhóm → mọi thành viên khác nhận call.invite trên kênh cá nhân (FR-002)")
        void create_groupCall_invitesAllOtherMembers() throws Exception {
            String roomId = createRoom();
            outboxRepo.deleteAll(); // bỏ event tạo phòng, chỉ soi event cuộc gọi

            createGroupCall(roomId);

            for (String memberId : java.util.List.of(bobId, carolId)) {
                boolean invited = outboxRepo.findAll().stream().anyMatch(e ->
                        e.getChannel().equals("system:" + memberId)
                                && e.getPayload().contains("call.invite"));
                assertThat(invited)
                        .as("thành viên %s phải nhận call.invite", memberId)
                        .isTrue();
            }
        }

        @Test
        @DisplayName("Thành viên vào sau khi cuộc gọi đang diễn ra (FR-014); một người rời — cuộc gọi tiếp tục (FR-006)")
        void join_midCall_thenOneLeaves_callContinues() throws Exception {
            String roomId = createRoom();
            String callId = callIdOf(createGroupCall(roomId));
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk());

            // carol vào sau khi call đã ACTIVE
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk());
            // bob rời — còn alice + carol → cuộc gọi tiếp tục
            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ACTIVE);
        }

        @Test
        @DisplayName("Người cuối cùng rời → cuộc gọi ENDED(completed) + đúng 1 tin nhắn (FR-015)")
        void lastParticipantLeaves_endsCall() throws Exception {
            String roomId = createRoom();
            String callId = callIdOf(createGroupCall(roomId));
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk());

            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());
            mvc.perform(post("/api/calls/" + callId + "/leave")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ENDED);
            assertThat(call.getOutcome()).isEqualTo(CallEntity.OUTCOME_COMPLETED);
            long callMessages = messageRepo.findAll().stream()
                    .filter(m -> MessageContentType.CALL.equals(m.getContentType()))
                    .count();
            assertThat(callMessages).isEqualTo(1);
        }

        @Test
        @DisplayName("Bị kick khỏi phòng khi đang trong cuộc gọi → bị đưa ra khỏi cuộc gọi (FR-018)")
        void kickedMember_isRemovedFromActiveCall() throws Exception {
            String roomId = createRoom();
            String callId = callIdOf(createGroupCall(roomId));
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk());
            mvc.perform(post("/api/calls/" + callId + "/accept")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk());

            // alice (admin) kick bob khỏi phòng
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .delete("/api/rooms/" + roomId + "/members/" + bobId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().is2xxSuccessful());

            var bobParticipant = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, bobId)).orElseThrow();
            assertThat(bobParticipant.getState())
                    .isEqualTo(CallParticipantEntity.STATE_LEFT);
            // cuộc gọi vẫn sống với alice + carol
            assertThat(callRepo.findById(callId).orElseThrow().getStatus())
                    .isEqualTo(CallEntity.STATUS_ACTIVE);
        }
    }

    @Nested
    @DisplayName("Timeout đổ chuông (job quét)")
    class RingTimeout {

        @Test
        @DisplayName("Đổ chuông quá 60s không ai nhận → ENDED(missed) + tin nhắn 'Cuộc gọi thoại nhỡ'")
        void sweep_ringingPastDeadline_endsWithMissed() throws Exception {
            // FR-005
            JsonNode joinInfo = createDmCall(aliceToken, bobId);
            String callId = callIdOf(joinInfo);

            // given — giả lập chuông đã reo quá hạn (ghi lùi ring_started_at)
            var call = callRepo.findById(callId).orElseThrow();
            var stale = new CallEntity(call.getId(), call.getConversationId(),
                    call.getInitiatorId(), call.getMediaType(),
                    Instant.now().minusSeconds(120));
            callRepo.save(stale);

            // when
            timeoutJob.sweep();

            // then
            var ended = callRepo.findById(callId).orElseThrow();
            assertThat(ended.getStatus()).isEqualTo(CallEntity.STATUS_ENDED);
            assertThat(ended.getOutcome()).isEqualTo(CallEntity.OUTCOME_MISSED);
            var message = messageRepo.jdbcFindById(ended.getMessageId()).orElseThrow();
            assertThat(message.getText()).isEqualTo("Cuộc gọi thoại nhỡ");
            // participant được mời chuyển missed — hiện "Cuộc gọi nhỡ" khi mở app
            var bobParticipant = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, bobId)).orElseThrow();
            assertThat(bobParticipant.getState()).isEqualTo(CallParticipantEntity.STATE_MISSED);
        }
    }
}
