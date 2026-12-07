package com.example.chat.chat.call.history;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.call.CallEntity;
import com.example.chat.chat.call.CallParticipantEntity;
import com.example.chat.chat.call.CallParticipantRepository;
import com.example.chat.chat.call.CallRepository;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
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
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("GET /api/calls/history — Lịch sử cuộc gọi (046)")
class CallHistoryIT {

    private static final Instant BASE_TIME = Instant.parse("2026-12-01T08:00:00Z");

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

    // Cùng bộ mock với CallControllerIT để dùng lại Spring context đã cache.
    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private LivekitRoomClient livekitRoomClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String aliceToken;
    private String bobToken;
    private String carolToken;
    private String aliceBobDmId;
    private String teamRoomId;

    @BeforeEach
    void setUp() {
        participantRepo.deleteAll();
        callRepo.deleteAll();
        outboxRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice", "Alice");
        bobId = saveUser("bob", "Bob");
        carolId = saveUser("carol", "Carol");
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");
        carolToken = jwt.issue(carolId, "carol");

        aliceBobDmId = saveConversation(ConversationEntity.TYPE_DM, null, aliceId, bobId);
        teamRoomId = saveConversation(ConversationEntity.TYPE_ROOM, "Nhóm Kế toán", aliceId, bobId, carolId);
    }

    @Nested
    @DisplayName("Góc nhìn người xem")
    class ViewerPerspective {

        @Test
        @DisplayName("Gọi đi DM đã nghe → OUTGOING + ANSWERED + thời lượng + tên và id người kia")
        void outgoingDmAnswered_returnsPeerAndDuration() throws Exception {
            // given — Alice gọi Bob, Bob nghe, nói 95 giây
            var call = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_COMPLETED, 95);
            participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
            participant(call, bobId, CallParticipantEntity.STATE_LEFT);

            // when
            JsonNode item = history(aliceToken).path("items").get(0);

            // then
            assertThat(item.path("callId").asText()).isEqualTo(call.getId());
            assertThat(item.path("direction").asText()).isEqualTo("OUTGOING");
            assertThat(item.path("result").asText()).isEqualTo("ANSWERED");
            assertThat(item.path("durationSeconds").asInt()).isEqualTo(95);
            assertThat(item.path("title").asText()).isEqualTo("Bob");
            assertThat(item.path("peerUserId").asText()).isEqualTo(bobId);
            assertThat(item.path("conversationType").asText()).isEqualTo("dm");
            assertThat(item.path("mediaType").asText()).isEqualTo("audio");
        }

        @Test
        @DisplayName("Cùng cuộc gọi đó nhìn từ phía Bob → INCOMING + ANSWERED, tên là Alice")
        void incomingDmAnswered_showsCallerAsTitle() throws Exception {
            var call = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_COMPLETED, 30);
            participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
            participant(call, bobId, CallParticipantEntity.STATE_LEFT);

            JsonNode item = history(bobToken).path("items").get(0);

            assertThat(item.path("direction").asText()).isEqualTo("INCOMING");
            assertThat(item.path("result").asText()).isEqualTo("ANSWERED");
            assertThat(item.path("title").asText()).isEqualTo("Alice");
            assertThat(item.path("peerUserId").asText()).isEqualTo(aliceId);
        }

        @Test
        @DisplayName("Gọi đến không nghe → MISSED, không có thời lượng; người gọi thấy NOT_ANSWERED")
        void incomingNotPickedUp_isMissedForCalleeAndNotAnsweredForCaller() throws Exception {
            var call = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_MISSED, null);
            participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
            participant(call, bobId, CallParticipantEntity.STATE_MISSED);

            JsonNode bobView = history(bobToken).path("items").get(0);
            JsonNode aliceView = history(aliceToken).path("items").get(0);

            assertThat(bobView.path("result").asText()).isEqualTo("MISSED");
            assertThat(bobView.path("durationSeconds").isNull()).as("cuộc gọi nhỡ không có thời lượng").isTrue();
            assertThat(aliceView.path("result").asText()).isEqualTo("NOT_ANSWERED");
        }

        @Test
        @DisplayName("Người nhận bấm từ chối → DECLINED")
        void incomingDeclined_returnsDeclined() throws Exception {
            var call = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_DECLINED, null);
            participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
            participant(call, bobId, CallParticipantEntity.STATE_DECLINED);

            assertThat(history(bobToken).path("items").get(0).path("result").asText()).isEqualTo("DECLINED");
        }

        @Test
        @DisplayName("Người gọi tự huỷ khi đang đổ chuông → CANCELLED")
        void outgoingCancelled_returnsCancelled() throws Exception {
            var call = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_CANCELLED, null);
            participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
            participant(call, bobId, CallParticipantEntity.STATE_MISSED);

            assertThat(history(aliceToken).path("items").get(0).path("result").asText()).isEqualTo("CANCELLED");
        }

        @Test
        @DisplayName("Cuộc gọi nhóm → tên nhóm, không có peerUserId; người nghe ANSWERED, người không nghe MISSED")
        void groupCall_usesRoomNameAndPerViewerResult() throws Exception {
            var call = endedCall(teamRoomId, aliceId, BASE_TIME, CallEntity.OUTCOME_COMPLETED, 600);
            participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
            participant(call, bobId, CallParticipantEntity.STATE_LEFT);
            participant(call, carolId, CallParticipantEntity.STATE_MISSED);

            JsonNode bobView = history(bobToken).path("items").get(0);
            JsonNode carolView = history(carolToken).path("items").get(0);

            assertThat(bobView.path("title").asText()).isEqualTo("Nhóm Kế toán");
            assertThat(bobView.path("peerUserId").isNull()).isTrue();
            assertThat(bobView.path("result").asText()).isEqualTo("ANSWERED");
            assertThat(carolView.path("result").asText()).isEqualTo("MISSED");
        }
    }

    @Nested
    @DisplayName("Lọc và sắp xếp")
    class Filtering {

        @Test
        @DisplayName("Mới nhất lên đầu; cuộc gọi đang đổ chuông chưa hiện")
        void newestFirst_andLiveCallsHidden() throws Exception {
            // given — 2 cuộc gọi đã kết thúc và 1 cuộc đang đổ chuông
            var older = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_COMPLETED, 10);
            participant(older, aliceId, CallParticipantEntity.STATE_LEFT);
            var newer = endedCall(teamRoomId, bobId, BASE_TIME.plus(1, ChronoUnit.HOURS),
                    CallEntity.OUTCOME_MISSED, null);
            participant(newer, aliceId, CallParticipantEntity.STATE_MISSED);
            var ringing = callRepo.save(new CallEntity("call_ringing", aliceBobDmId, bobId,
                    CallEntity.MEDIA_VIDEO, BASE_TIME.plus(2, ChronoUnit.HOURS)));
            participant(ringing, aliceId, CallParticipantEntity.STATE_INVITED);

            // when
            JsonNode items = history(aliceToken).path("items");

            // then
            assertThat(callIdsOf(items)).containsExactly(newer.getId(), older.getId());
        }

        @Test
        @DisplayName("Không thấy cuộc gọi mình không tham gia")
        void callsWithoutViewer_areNotListed() throws Exception {
            var call = endedCall(teamRoomId, bobId, BASE_TIME, CallEntity.OUTCOME_COMPLETED, 5);
            participant(call, bobId, CallParticipantEntity.STATE_LEFT);
            participant(call, carolId, CallParticipantEntity.STATE_LEFT);

            assertThat(history(aliceToken).path("items")).isEmpty();
        }

        @Test
        @DisplayName("Đã xoá lịch sử hội thoại → ẩn cuộc gọi trước mốc xoá, giữ cuộc gọi sau")
        void callsBeforeHistoryCleared_areHidden() throws Exception {
            // given — Alice xoá lịch sử DM giữa hai cuộc gọi
            var beforeClear = endedCall(aliceBobDmId, aliceId, BASE_TIME, CallEntity.OUTCOME_COMPLETED, 5);
            participant(beforeClear, aliceId, CallParticipantEntity.STATE_LEFT);
            var afterClear = endedCall(aliceBobDmId, bobId, BASE_TIME.plus(2, ChronoUnit.HOURS),
                    CallEntity.OUTCOME_COMPLETED, 5);
            participant(afterClear, aliceId, CallParticipantEntity.STATE_LEFT);
            var aliceMembership = memberRepo.findById(new ConversationMemberEntity.Key(aliceBobDmId, aliceId))
                    .orElseThrow();
            aliceMembership.setHistoryClearedAt(BASE_TIME.plus(1, ChronoUnit.HOURS));
            memberRepo.save(aliceMembership);

            assertThat(callIdsOf(history(aliceToken).path("items"))).containsExactly(afterClear.getId());
        }
    }

    @Nested
    @DisplayName("Phân trang")
    class Paging {

        @Test
        @DisplayName("limit=2 trên 3 cuộc gọi (2 cuộc trùng giờ) → 2 trang, không lặp không sót")
        void pagesAcrossTiedTimestamps_withoutDuplicatesOrGaps() throws Exception {
            // given — hai cuộc gọi cùng thời điểm để kiểm con trỏ (thời điểm, id)
            List<String> expectedOrder = new ArrayList<>();
            var latest = endedCall(aliceBobDmId, aliceId, BASE_TIME.plus(1, ChronoUnit.HOURS),
                    CallEntity.OUTCOME_COMPLETED, 5);
            var tiedB = endedCallWithId("call_tied_b", aliceBobDmId, BASE_TIME);
            var tiedA = endedCallWithId("call_tied_a", aliceBobDmId, BASE_TIME);
            for (var call : List.of(latest, tiedB, tiedA)) {
                participant(call, aliceId, CallParticipantEntity.STATE_LEFT);
                expectedOrder.add(call.getId());
            }

            // when
            JsonNode firstPage = history(aliceToken, "?limit=2");
            String cursor = firstPage.path("nextCursor").asText();
            JsonNode secondPage = history(aliceToken, "?limit=2&cursor=" + cursor);

            // then
            List<String> seen = new ArrayList<>(callIdsOf(firstPage.path("items")));
            seen.addAll(callIdsOf(secondPage.path("items")));
            assertThat(seen).containsExactlyElementsOf(expectedOrder);
            assertThat(secondPage.path("nextCursor").isNull()).as("trang cuối không còn con trỏ").isTrue();
        }

        @Test
        @DisplayName("Con trỏ không giải mã được → 400 INVALID_CURSOR")
        void invalidCursor_returns400() throws Exception {
            mvc.perform(get("/api/calls/history?cursor=khong-hop-le")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_CURSOR"));
        }
    }

    @Test
    @DisplayName("Thiếu Authorization header → 401")
    void missingToken_returns401() throws Exception {
        mvc.perform(get("/api/calls/history")).andExpect(status().isUnauthorized());
    }

    // ===== helpers =====

    private JsonNode history(String token) throws Exception {
        return history(token, "");
    }

    private JsonNode history(String token, String query) throws Exception {
        String body = mvc.perform(get("/api/calls/history" + query)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return json.readTree(body);
    }

    private static List<String> callIdsOf(JsonNode items) {
        List<String> ids = new ArrayList<>();
        items.forEach(item -> ids.add(item.path("callId").asText()));
        return ids;
    }

    private String saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
        return id;
    }

    private String saveConversation(String type, String name, String ownerId, String... memberIds) {
        String id = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        String dmKey = ConversationEntity.TYPE_DM.equals(type) ? id : null;
        conversationRepo.save(new ConversationEntity(id, type, dmKey, name, ownerId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(id, ownerId, ConversationMemberEntity.ROLE_ADMIN, Instant.now()));
        for (String memberId : memberIds) {
            if (!memberId.equals(ownerId)) {
                memberRepo.save(new ConversationMemberEntity(id, memberId,
                        ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
            }
        }
        return id;
    }

    /** Cuộc gọi đã kết thúc; {@code talkSeconds} null = chưa ai nghe máy. */
    private CallEntity endedCall(String conversationId, String initiatorId, Instant startedAt,
                                 String outcome, Integer talkSeconds) {
        String id = "call_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16);
        var call = new CallEntity(id, conversationId, initiatorId, CallEntity.MEDIA_AUDIO, startedAt);
        call.setStatus(CallEntity.STATUS_ENDED);
        call.setOutcome(outcome);
        if (talkSeconds != null) {
            Instant answeredAt = startedAt.plusSeconds(5);
            call.setAnsweredAt(answeredAt);
            call.setEndedAt(answeredAt.plusSeconds(talkSeconds));
        } else {
            call.setEndedAt(startedAt.plusSeconds(30));
        }
        return callRepo.save(call);
    }

    private CallEntity endedCallWithId(String id, String conversationId, Instant startedAt) {
        var call = new CallEntity(id, conversationId, aliceId, CallEntity.MEDIA_AUDIO, startedAt);
        call.setStatus(CallEntity.STATUS_ENDED);
        call.setOutcome(CallEntity.OUTCOME_CANCELLED);
        call.setEndedAt(startedAt.plusSeconds(10));
        return callRepo.save(call);
    }

    private void participant(CallEntity call, String userId, String state) {
        participantRepo.save(new CallParticipantEntity(call.getId(), userId, state));
    }
}
