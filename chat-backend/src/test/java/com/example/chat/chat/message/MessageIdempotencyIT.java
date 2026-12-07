package com.example.chat.chat.message;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.dm.DmService;
import com.example.chat.chat.room.RoomMessageService;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 033 — Gửi tin idempotent theo clientMessageId: hàng đợi phía client gửi
 * lại rất nhiều lần, server phải bảo đảm đúng một tin và không phát lại side-effect.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MessageIdempotencyIT {

    private static final int CONCURRENT_SENDS = 20;

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private DmService dmService;
    @Autowired private RoomMessageService roomMessageService;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice033", "Alice").getId();
        bobId = saveUser("bob033", "Bob").getId();
        aliceToken = jwt.issue(aliceId, "alice033");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("Gửi đồng thời cùng clientMessageId")
    class ConcurrentSends {

        @Test
        // FR-023: tối đa một tin cho mỗi (người gửi, clientMessageId), kể cả khi đồng thời
        @DisplayName("20 lần gửi DM song song cùng mã tin → đúng 1 tin, mọi lần nhận cùng id")
        void shouldPersistExactlyOneDm_whenSameClientIdSentConcurrently() throws Exception {
            // given — hội thoại đã có sẵn để các luồng không đua nhau tạo hội thoại
            dmService.send(aliceId, bobId, textRequest("khởi tạo", "cm-warmup")).block();
            var duplicatedRequest = textRequest("chỉ một lần thôi", "cm-race-dm");

            // when
            Set<String> returnedIds = runConcurrently(
                    () -> dmService.send(aliceId, bobId, duplicatedRequest).block().id());

            // then
            assertThat(returnedIds).as("mọi lần gửi trả về cùng một tin").hasSize(1);
            assertThat(countMessages(aliceId, "cm-race-dm")).isEqualTo(1);
            assertThat(countOutboxEvents(ChannelNames.dm(aliceId, bobId)))
                    .as("chỉ 2 sự kiện realtime: tin khởi tạo và tin gửi đồng thời")
                    .isEqualTo(2);
        }

        @Test
        // FR-023
        @DisplayName("20 lần gửi tin nhóm song song cùng mã tin → đúng 1 tin")
        void shouldPersistExactlyOneRoomMessage_whenSameClientIdSentConcurrently() throws Exception {
            // given
            String roomId = saveRoomWithMembers(aliceId, bobId);
            var duplicatedRequest = textRequest("chào cả nhóm", "cm-race-room");

            // when
            Set<String> returnedIds = runConcurrently(
                    () -> roomMessageService.sendMessage(aliceId, roomId, duplicatedRequest).block().id());

            // then
            assertThat(returnedIds).hasSize(1);
            assertThat(countMessages(aliceId, "cm-race-room")).isEqualTo(1);
            assertThat(countOutboxEvents(ChannelNames.room(roomId))).isEqualTo(1);
        }

        @Test
        @DisplayName("Hai người gửi khác nhau trùng mã tin → mỗi người một tin")
        void shouldPersistBoth_whenDifferentSendersShareClientId() {
            dmService.send(aliceId, bobId, textRequest("từ Alice", "cm-shared")).block();
            dmService.send(bobId, aliceId, textRequest("từ Bob", "cm-shared")).block();

            assertThat(countMessages(aliceId, "cm-shared")).isEqualTo(1);
            assertThat(countMessages(bobId, "cm-shared")).isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("Gửi lại tin đã lưu")
    class Replay {

        @Test
        // FR-024: gửi trùng không phát lại realtime / notify / push
        @DisplayName("DM gửi lại cùng mã tin → 200 cùng id, không thêm sự kiện realtime nào")
        void shouldNotRepublish_whenDmReplayed() throws Exception {
            var body = Map.of("text", "xin chào", "clientMessageId", "cm-replay-dm");

            String firstId = sendAndExtractId("/api/chat/dm/" + bobId + "/messages", body);
            int eventsAfterFirstSend = countAllOutboxEventsFor(aliceId, bobId);
            String secondId = sendAndExtractId("/api/chat/dm/" + bobId + "/messages", body);

            assertThat(secondId).isEqualTo(firstId);
            assertThat(countAllOutboxEventsFor(aliceId, bobId))
                    .as("gửi lại không được sinh thêm sự kiện realtime / message.notify")
                    .isEqualTo(eventsAfterFirstSend);
        }

        @Test
        // FR-024
        @DisplayName("Tin nhóm gửi lại cùng mã tin → 200 cùng id, chỉ 1 sự kiện trên kênh nhóm")
        void shouldNotRepublish_whenRoomMessageReplayed() throws Exception {
            String roomId = saveRoomWithMembers(aliceId, bobId);
            var body = Map.of("text", "họp lúc 3h", "clientMessageId", "cm-replay-room");

            String firstId = sendAndExtractId("/api/rooms/" + roomId + "/messages", body);
            String secondId = sendAndExtractId("/api/rooms/" + roomId + "/messages", body);

            assertThat(secondId).isEqualTo(firstId);
            assertThat(countMessages(aliceId, "cm-replay-room")).isEqualTo(1);
            assertThat(countOutboxEvents(ChannelNames.room(roomId))).isEqualTo(1);
        }

        @Test
        // FR-024, FR-026: áp dụng cả My Documents
        @DisplayName("My Documents gửi lại cùng mã tin → 200 cùng id, chỉ 1 sự kiện trên kênh kho")
        void shouldNotRepublish_whenMyDocumentsMessageReplayed() throws Exception {
            var body = Map.of("text", "ghi chú cho mình", "clientMessageId", "cm-replay-self");

            String firstId = sendAndExtractId("/api/me/documents/messages", body);
            String secondId = sendAndExtractId("/api/me/documents/messages", body);

            assertThat(secondId).isEqualTo(firstId);
            assertThat(countOutboxEvents(ChannelNames.self(aliceId))).isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("Validation clientMessageId")
    class Validation {

        @Test
        @DisplayName("clientMessageId dài 65 ký tự → 400 VALIDATION_FAILED")
        void shouldReturn400_whenClientMessageIdTooLong() throws Exception {
            var tooLongClientId = "c".repeat(65);
            var body = Map.of("text", "hi", "clientMessageId", tooLongClientId);

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }
    }

    // -------------------------------------------------------------------------

    private static DmDtos.SendMessageRequest textRequest(String text, String clientMessageId) {
        return new DmDtos.SendMessageRequest(
                text, clientMessageId, null, null, null, null, null, null, null, null, null);
    }

    private Set<String> runConcurrently(Callable<String> send) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(CONCURRENT_SENDS);
        try {
            CountDownLatch startTogether = new CountDownLatch(1);
            List<Future<String>> results = new ArrayList<>();
            for (int i = 0; i < CONCURRENT_SENDS; i++) {
                results.add(pool.submit(() -> {
                    startTogether.await();
                    return send.call();
                }));
            }
            startTogether.countDown();
            Set<String> ids = new HashSet<>();
            for (Future<String> result : results) {
                ids.add(result.get(30, TimeUnit.SECONDS));
            }
            return ids;
        } finally {
            pool.shutdownNow();
        }
    }

    private String sendAndExtractId(String path, Map<String, ?> body) throws Exception {
        MvcResult async = mvc.perform(post(path)
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(request().asyncStarted())
                .andReturn();
        MvcResult result = mvc.perform(asyncDispatch(async))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(result.getResponse().getContentAsString()).get("id").asText();
    }

    private int countMessages(String senderId, String clientMessageId) {
        Integer count = jdbc.queryForObject(
                "SELECT COUNT(*) FROM messages WHERE sender_id = ? AND client_message_id = ?",
                Integer.class, senderId, clientMessageId);
        return count == null ? 0 : count;
    }

    private int countOutboxEvents(String channel) {
        Integer count = jdbc.queryForObject(
                "SELECT COUNT(*) FROM outbox_events WHERE channel = ?", Integer.class, channel);
        return count == null ? 0 : count;
    }

    /** Kênh chat DM + kênh system của cả hai người (conversation.joined, message.notify). */
    private int countAllOutboxEventsFor(String userA, String userB) {
        return countOutboxEvents(ChannelNames.dm(userA, userB))
                + countOutboxEvents("system:" + userA)
                + countOutboxEvents("system:" + userB);
    }

    private String saveRoomWithMembers(String adminId, String memberId) {
        var now = Instant.now();
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                ConversationEntity.TYPE_ROOM, null, "Nhóm 033", adminId, now);
        conversationRepo.save(room);
        memberRepo.save(new ConversationMemberEntity(room.getId(), adminId,
                ConversationMemberEntity.ROLE_ADMIN, now));
        memberRepo.save(new ConversationMemberEntity(room.getId(), memberId,
                ConversationMemberEntity.ROLE_MEMBER, now));
        return room.getId();
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }
}
