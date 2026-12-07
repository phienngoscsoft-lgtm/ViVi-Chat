package com.example.chat.livekit;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.call.CallEntity;
import com.example.chat.chat.call.CallParticipantEntity;
import com.example.chat.chat.call.CallParticipantRepository;
import com.example.chat.chat.call.CallRepository;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.outbox.OutboxEventRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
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
import java.security.MessageDigest;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("LivekitWebhookController — Tín hiệu media plane (017)")
class LivekitWebhookControllerIT {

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
    @Autowired private LivekitProperties livekitProps;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private String bobToken;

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
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    /** Tạo cuộc gọi alice→bob rồi bob accept — trả callId của cuộc gọi ACTIVE. */
    private String activeCall() throws Exception {
        String resp = mvc.perform(post("/api/calls")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("peerId", bobId, "mediaType", "audio"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        String callId = json.readTree(resp).path("call").path("id").asText();
        mvc.perform(post("/api/calls/" + callId + "/accept")
                        .header("Authorization", "Bearer " + bobToken))
                .andExpect(status().isOk());
        return callId;
    }

    private String webhookBody(String event, String callId, String identity,
                               String disconnectReason) throws Exception {
        var participant = new java.util.HashMap<String, Object>();
        participant.put("identity", identity);
        if (disconnectReason != null) {
            participant.put("disconnectReason", disconnectReason);
        }
        return json.writeValueAsString(Map.of(
                "event", event,
                "room", Map.of("name", "call-" + callId),
                "participant", participant));
    }

    /** Ký JWT webhook đúng chuẩn LiveKit: HS256(api secret) + claim sha256(body). */
    private String signWebhook(String body) throws Exception {
        byte[] hash = MessageDigest.getInstance("SHA-256")
                .digest(body.getBytes(StandardCharsets.UTF_8));
        return Jwts.builder()
                .issuer(livekitProps.apiKey())
                .claim("sha256", Base64.getEncoder().encodeToString(hash))
                .issuedAt(new Date())
                .expiration(new Date(System.currentTimeMillis() + 60_000))
                .signWith(Keys.hmacShaKeyFor(livekitProps.apiSecret().getBytes()), Jwts.SIG.HS256)
                .compact();
    }

    private void postWebhook(String body, String signature, int expectedStatus) throws Exception {
        var request = post("/api/livekit/webhook")
                .contentType(MediaType.APPLICATION_JSON)
                .content(body);
        if (signature != null) {
            request.header("Authorization", signature);
        }
        mvc.perform(request).andExpect(status().is(expectedStatus));
    }

    @Nested
    @DisplayName("Xác thực chữ ký")
    class Signature {

        @Test
        @DisplayName("Thiếu header Authorization → 401")
        void receive_withoutSignature_returns401() throws Exception {
            String body = webhookBody("room_finished", "call_x", "", null);
            postWebhook(body, null, 401);
        }

        @Test
        @DisplayName("Chữ ký ký bằng secret khác → 401")
        void receive_wrongSecret_returns401() throws Exception {
            String body = webhookBody("room_finished", "call_x", "", null);
            String forged = Jwts.builder()
                    .claim("sha256", "khong-quan-trong")
                    .signWith(Keys.hmacShaKeyFor(
                            "wrong-secret-wrong-secret-wrong-secret!!".getBytes()), Jwts.SIG.HS256)
                    .compact();
            postWebhook(body, forged, 401);
        }

        @Test
        @DisplayName("Chữ ký đúng nhưng body bị sửa (sha256 lệch) → 401")
        void receive_tamperedBody_returns401() throws Exception {
            String original = webhookBody("room_finished", "call_x", "", null);
            String signature = signWebhook(original);
            String tampered = original.replace("room_finished", "room_started");
            postWebhook(tampered, signature, 401);
        }
    }

    @Nested
    @DisplayName("participant_joined / participant_left")
    class ParticipantEvents {

        @Test
        @DisplayName("participant_joined → set joinedAt (media đã nối thật)")
        void participantJoined_setsJoinedAt() throws Exception {
            String callId = activeCall();
            String body = webhookBody("participant_joined", callId, bobId, null);

            postWebhook(body, signWebhook(body), 200);

            var participant = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, bobId)).orElseThrow();
            assertThat(participant.getJoinedAt()).isNotNull();
        }

        @Test
        @DisplayName("participant_left chủ động (CLIENT_INITIATED) trong cuộc 1-1 → cuộc gọi kết thúc completed")
        void participantLeft_clientInitiated_endsDmCall() throws Exception {
            // FR-006/FR-015: 1-1 một bên rời là hết cuộc gọi
            String callId = activeCall();
            String body = webhookBody("participant_left", callId, bobId, "CLIENT_INITIATED");

            postWebhook(body, signWebhook(body), 200);

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ENDED);
            assertThat(call.getOutcome()).isEqualTo(CallEntity.OUTCOME_COMPLETED);
        }

        @Test
        @DisplayName("participant_left do rớt mạng → KHÔNG kết thúc ngay, chỉ đặt disconnectedAt (grace 30s — FR-012)")
        void participantLeft_disconnection_marksDisconnectedOnly() throws Exception {
            String callId = activeCall();
            String body = webhookBody("participant_left", callId, bobId, "SIGNAL_CLOSE");

            postWebhook(body, signWebhook(body), 200);

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus())
                    .as("cuộc gọi phải còn sống trong grace period")
                    .isEqualTo(CallEntity.STATUS_ACTIVE);
            var participant = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, bobId)).orElseThrow();
            assertThat(participant.getDisconnectedAt()).isNotNull();
        }
    }

    @Nested
    @DisplayName("Grace reconnect hết hạn (job quét — FR-012)")
    class ReconnectGrace {

        @Autowired
        private com.example.chat.chat.call.CallRingTimeoutJob timeoutJob;

        @Test
        @DisplayName("Rớt mạng quá 30s không quay lại → cuộc gọi ENDED(disconnected) + tin nhắn ghi thời lượng")
        void sweep_disconnectedPastGrace_endsWithDisconnected() throws Exception {
            // given — bob rớt mạng (webhook participant_left không chủ động)
            String callId = activeCall();
            String body = webhookBody("participant_left", callId, bobId, "SIGNAL_CLOSE");
            postWebhook(body, signWebhook(body), 200);

            // ghi lùi disconnected_at quá grace 30s
            var participant = participantRepo
                    .findById(new CallParticipantEntity.Key(callId, bobId)).orElseThrow();
            participant.setDisconnectedAt(Instant.now().minusSeconds(120));
            participantRepo.save(participant);

            // when
            timeoutJob.sweep();

            // then
            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ENDED);
            assertThat(call.getOutcome()).isEqualTo(CallEntity.OUTCOME_DISCONNECTED);
            assertThat(call.getMessageId())
                    .as("cuộc gọi gián đoạn vẫn phải để lại tin nhắn (FR-007)")
                    .isNotNull();
        }
    }

    @Nested
    @DisplayName("room_finished")
    class RoomFinished {

        @Test
        @DisplayName("room_finished gửi 2 lần → cuộc gọi ENDED(completed) + vẫn đúng 1 tin nhắn call (SC-004)")
        void roomFinished_duplicated_endsOnceWithSingleMessage() throws Exception {
            String callId = activeCall();
            String body = webhookBody("room_finished", callId, "", null);

            postWebhook(body, signWebhook(body), 200);
            postWebhook(body, signWebhook(body), 200);

            var call = callRepo.findById(callId).orElseThrow();
            assertThat(call.getStatus()).isEqualTo(CallEntity.STATUS_ENDED);
            assertThat(call.getOutcome()).isEqualTo(CallEntity.OUTCOME_COMPLETED);
            long callMessages = messageRepo.findAll().stream()
                    .filter(m -> MessageContentType.CALL.equals(m.getContentType()))
                    .count();
            assertThat(callMessages)
                    .as("webhook trùng không được sinh tin nhắn thứ hai")
                    .isEqualTo(1);
        }
    }
}
