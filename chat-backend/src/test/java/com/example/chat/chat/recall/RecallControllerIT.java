package com.example.chat.chat.recall;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.pin.MessagePinEntity;
import com.example.chat.chat.pin.MessagePinEventEntity;
import com.example.chat.chat.pin.MessagePinEventRepository;
import com.example.chat.chat.pin.MessagePinRepository;
import com.example.chat.chat.reaction.MessageReactionEntity;
import com.example.chat.chat.reaction.MessageReactionRepository;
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
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * IT cho POST /api/chat/messages/{id}/recall (US2).
 *
 * Cover các yêu cầu spec:
 *  - FR-008 không giới hạn thời gian (Zalo Round 2 Q1)
 *  - FR-009 chỉ sender mới recall
 *  - FR-010 text=null sau recall
 *  - FR-011 publish event realtime
 *  - FR-012 idempotent
 *  - FR-013 cascade xoá reactions
 *  - FR-013a auto-unpin + log pin event
 *  - FR-013b bookmark KHÔNG cascade (verify ở US5)
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RecallControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageReactionRepository reactionRepo;
    @Autowired private MessagePinRepository pinRepo;
    @Autowired private MessagePinEventRepository pinEventRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private String bobToken;
    private ConversationEntity dm;
    private String dmChannel;

    @BeforeEach
    void setUp() {
        pinEventRepo.deleteAll();
        pinRepo.deleteAll();
        reactionRepo.deleteAll();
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

        dm = saveDmConversation(aliceId, bobId);
        dmChannel = "chat:dm:" + dm.getDmKey();

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private ConversationEntity saveDmConversation(String a, String b) {
        var sorted = a.compareTo(b) <= 0 ? a + "_" + b : b + "_" + a;
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                "dm", sorted, null, a, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), a, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), b, "member", Instant.now()));
        return conv;
    }

    /** Lưu trực tiếp tin nhắn bypass HTTP để test recall không phụ thuộc luồng send. */
    private MessageEntity seedMessage(String senderId, String text) {
        var m = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                dm.getId(), senderId, null, "text", text, Instant.now());
        return messageRepo.save(m);
    }

    /** Nhóm với danh sách thành viên cho trước; người đầu tiên là admin tạo nhóm. */
    private ConversationEntity saveRoomConversation(String creatorId, String... otherMemberIds) {
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                "room", null, "Nhóm test", creatorId, Instant.now());
        conversationRepo.save(room);
        memberRepo.save(new ConversationMemberEntity(room.getId(), creatorId, "admin", Instant.now()));
        for (var memberId : otherMemberIds) {
            memberRepo.save(new ConversationMemberEntity(room.getId(), memberId, "member", Instant.now()));
        }
        return room;
    }

    /** Tin trong một hội thoại bất kỳ (dùng cho nhóm) — bypass HTTP như seedMessage. */
    private MessageEntity seedMessageIn(ConversationEntity conv, String senderId,
                                        String contentType, String text) {
        var m = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conv.getId(), senderId, null, contentType, text, Instant.now());
        return messageRepo.save(m);
    }

    @Nested
    @DisplayName("Happy path")
    class Happy {

        @Test
        @DisplayName("Sender recall tin của chính mình → 200 + text=null + publish message.recalled")
        // FR-008, FR-010, FR-011
        void senderRecallsOwnMessage() throws Exception {
            var msg = seedMessage(aliceId, "lương 50tr");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messageId").value(msg.getId()))
                    .andExpect(jsonPath("$.recalledAt").isNumber());

            var after = messageRepo.jdbcFindById(msg.getId()).orElseThrow();
            assertThat(after.isRecalled()).isTrue();
            assertThat(after.getText()).isNull();
            assertThat(after.getRecalledAt()).isNotNull();

            // FR-011 — publish 1 event message.recalled trên đúng channel DM
            // (RT-01: qua outbox → async, chờ bằng timeout).
            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq(dmChannel),
                    // RT-01: payload đi qua outbox → serialize/deserialize thành Map
                    // (mất kiểu record). Kiểm tra theo cấu trúc JSON trên dây.
                    org.mockito.ArgumentMatchers.argThat(payload ->
                            payload instanceof java.util.Map<?, ?> m
                                    && "message.recalled".equals(m.get("type"))
                                    && msg.getId().equals(m.get("messageId"))));
        }

        @Test
        @DisplayName("Recall tin gửi trong vòng 24h → 200")
        void recallWithinWindow_succeeds() throws Exception {
            var msg = seedMessage(aliceId, "tin bình thường");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.error").doesNotExist());
        }

        @Test
        @DisplayName("Recall tin gửi quá 24h → 409 RECALL_WINDOW_EXPIRED")
        void recallExpiredMessage_returns409() throws Exception {
            var msg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dm.getId(), aliceId, null, "text", "tin quá 24h", Instant.now().minus(java.time.Duration.ofHours(25)));
            messageRepo.jdbcSave(msg);

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("RECALL_WINDOW_EXPIRED"));
        }
    }

    @Nested
    @DisplayName("Idempotency")
    class Idempotent {

        @Test
        @DisplayName("Recall 2 lần → cùng recalledAt + chỉ 1 event publish (FR-012)")
        void idempotent_only_one_event_published() throws Exception {
            var msg = seedMessage(aliceId, "test idempotent");

            var firstRes = mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andReturn();
            long firstRecalledAt = json.readTree(firstRes.getResponse().getContentAsString())
                    .get("recalledAt").asLong();

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.recalledAt").value(firstRecalledAt));

            // Chỉ 1 event message.recalled được publish (FR-012 idempotent)
            verify(centrifugoClient, timeout(2000).times(1)).publish(
                    org.mockito.ArgumentMatchers.eq(dmChannel),
                    org.mockito.ArgumentMatchers.argThat(p ->
                            p instanceof java.util.Map<?, ?> m
                                    && "message.recalled".equals(m.get("type"))));
        }
    }

    @Nested
    @DisplayName("Cascade")
    class Cascade {

        @Test
        @DisplayName("Cascade xoá toàn bộ reactions (FR-013 — Zalo Round 2 Q2)")
        void cascadeDeletesReactions() throws Exception {
            var msg = seedMessage(aliceId, "có react");
            reactionRepo.save(new MessageReactionEntity(msg.getId(), aliceId, "👍", Instant.now()));
            reactionRepo.save(new MessageReactionEntity(msg.getId(), bobId, "❤️", Instant.now()));
            assertThat(reactionRepo.findByMessageIds(java.util.List.of(msg.getId()))).hasSize(2);

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            assertThat(reactionRepo.findByMessageIds(java.util.List.of(msg.getId())))
                    .as("reactions phải bị xoá cascade khi recall")
                    .isEmpty();
        }

        @Test
        @DisplayName("Cascade auto-unpin + log pin event 'auto-by-recall' (FR-013a)")
        void cascadeUnpinAndLogEvent() throws Exception {
            var msg = seedMessage(aliceId, "có pin");
            pinRepo.save(new MessagePinEntity(msg.getId(), dm.getId(), bobId, Instant.now()));
            long pinEventCountBefore = pinEventRepo.count();

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            assertThat(pinRepo.findById(msg.getId()))
                    .as("pin phải tự xoá khi tin gốc recall")
                    .isEmpty();
            assertThat(pinEventRepo.count())
                    .as("1 pin event 'unpin' (reason=auto-by-recall) phải được log")
                    .isEqualTo(pinEventCountBefore + 1);
        }

        @Test
        // Rà soát DB 2026-09-26: API giấu nội dung tin thu hồi nhưng DB/backup vẫn giữ
        @DisplayName("Thu hồi tin kèm tệp và link → DB không còn tên tệp, link; chỉ giữ tham chiếu object cho job dọn tệp")
        void recallFileMessage_wipesMetadataButKeepsStorageReference() throws Exception {
            // given
            var msg = new MessageEntity("m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dm.getId(), aliceId, null, "file", "xem https://bi-mat.example", Instant.now());
            msg.setAttachmentId("att_secret");
            msg.setAttachmentObjectKey("file/2026/09/att_secret.pdf");
            msg.setAttachmentName("bang-luong-thang-9.pdf");
            msg.setAttachmentMime("application/pdf");
            msg.setHasUrl(true);
            msg.setFirstUrl("https://bi-mat.example");
            messageRepo.jdbcSave(msg);

            // when
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then
            var row = jdbc.queryForMap(
                    "select metadata::text as metadata, first_url, has_url from messages where id = ?", msg.getId());
            assertThat(json.readTree((String) row.get("metadata")))
                    .as("chỉ còn tham chiếu object — MessageGcJob cần nó để xoá tệp khi hết hạn giữ")
                    .isEqualTo(json.readTree("""
                            {"attachment_id": "att_secret", "attachment_object_key": "file/2026/09/att_secret.pdf"}
                            """));
            assertThat(row.get("first_url")).as("link trong tin đã thu hồi").isNull();
            assertThat(row.get("has_url")).isEqualTo(false);
        }

        @Test
        @DisplayName("Thu hồi tin đã có người trả lời → tin trả lời mất trích đoạn trong DB và được đánh dấu tin gốc đã thu hồi")
        void recallQuotedMessage_wipesSnippetInReplies() throws Exception {
            // given
            var original = seedMessage(aliceId, "số tài khoản 0123456789");
            var reply = new MessageEntity("m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dm.getId(), bobId, null, "text", "ok đã nhận", Instant.now());
            reply.setReplyToMessageId(original.getId());
            reply.setReplyToSnippet("số tài khoản 0123456789");
            reply.setReplyToSenderId(aliceId);
            reply.setReplyToSenderName("Alice");
            messageRepo.jdbcSave(reply);

            // when
            mvc.perform(post("/api/chat/messages/" + original.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then
            var row = jdbc.queryForMap(
                    "select reply_to_snippet, reply_to_is_recalled from messages where id = ?", reply.getId());
            assertThat(row.get("reply_to_snippet")).as("trích đoạn nội dung đã thu hồi").isNull();
            assertThat(row.get("reply_to_is_recalled")).isEqualTo(true);
        }

        @Test
        // Rà soát DB 2026-09-26: sự kiện ghim chụp trích đoạn lúc ghim, lịch sử ghim trả nó ra API
        @DisplayName("Thu hồi tin đang ghim → mọi sự kiện ghim/bỏ ghim của tin không còn trích đoạn nội dung")
        void recallPinnedMessage_wipesPreviewsInPinHistory() throws Exception {
            // given — Bob ghim tin của Alice, sự kiện ghim đã chụp trích đoạn
            var msg = seedMessage(aliceId, "mật khẩu wifi: hoa-sen-2026");
            pinRepo.save(new MessagePinEntity(msg.getId(), dm.getId(), bobId, Instant.now()));
            savePinEvent(msg, "pin", "mật khẩu wifi: hoa-sen-2026");

            // when
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then
            assertThat(pinEventPreviewsOf(msg))
                    .as("sự kiện 'ghim' cũ và sự kiện 'bỏ ghim' do thu hồi")
                    .hasSize(2)
                    .allMatch(String::isEmpty);
        }

        @Test
        @DisplayName("Thu hồi tin đã từng ghim rồi bỏ ghim → các sự kiện cũ cũng mất trích đoạn")
        void recallPreviouslyPinnedMessage_wipesOldPinEventPreviews() throws Exception {
            // given — tin đã được ghim rồi bỏ ghim trước khi thu hồi, hiện không còn ghim
            var msg = seedMessage(aliceId, "số thẻ 4111 1111 1111 1111");
            savePinEvent(msg, "pin", "số thẻ 4111 1111 1111 1111");
            savePinEvent(msg, "unpin", "số thẻ 4111 1111 1111 1111");

            // when
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then
            assertThat(pinEventPreviewsOf(msg)).hasSize(2).allMatch(String::isEmpty);
        }

        private void savePinEvent(MessageEntity msg, String action, String preview) {
            pinEventRepo.save(new MessagePinEventEntity(
                    "pe_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dm.getId(), msg.getId(), bobId, action, preview, Instant.now()));
        }

        private java.util.List<String> pinEventPreviewsOf(MessageEntity msg) {
            return jdbc.queryForList(
                    "select message_preview from message_pin_events where message_id = ?",
                    String.class, msg.getId());
        }

        @Test
        @DisplayName("Thu hồi tin cuối → danh sách hội thoại trả lastMessage.recalled=true")
        // Thiếu cờ này client sẽ dựng nhãn theo contentType và hiện "[Hình ảnh]"
        // cho một tin không còn nội dung.
        void recallLastMessage_marksPreviewAsRecalled() throws Exception {
            var msg = seedMessage(aliceId, "tin cuối");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .get("/api/conversations")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].lastMessage.id").value(msg.getId()))
                    .andExpect(jsonPath("$.items[0].lastMessage.recalled").value(true));
        }

        @Test
        @DisplayName("Thu hồi tin chưa đọc → badge chưa đọc của người nhận giảm")
        void recall_dropsUnreadCountOfRecipient() throws Exception {
            // given — Alice gửi 2 tin, Bob chưa đọc
            var first = seedMessage(aliceId, "tin 1");
            seedMessage(aliceId, "tin 2");
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .get("/api/conversations")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(jsonPath("$.items[0].unreadCount").value(2));

            // when
            mvc.perform(post("/api/chat/messages/" + first.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — tin đã thu hồi không còn nội dung nên không tính là chưa đọc
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .get("/api/conversations")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].unreadCount").value(1));
        }

        @Test
        @DisplayName("Recall tin không có pin/reactions → không log thêm pin event")
        void recall_noReactionsNoPin_noExtraPinEvent() throws Exception {
            var msg = seedMessage(aliceId, "tin sạch");
            long pinEventCountBefore = pinEventRepo.count();

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            assertThat(pinEventRepo.count()).isEqualTo(pinEventCountBefore);
        }
    }

    @Nested
    @DisplayName("Tin đã thu hồi không nhận thêm ghim / cảm xúc")
    class AfterRecall {

        @Test
        // Rà soát DB 2026-09-26: ghim tạo lại bản sao trích đoạn, cảm xúc hiện trên tin rỗng
        @DisplayName("Ghim tin đã thu hồi → 409 MESSAGE_RECALLED, không có ghim nào được tạo")
        void pinRecalledMessage_returns409() throws Exception {
            // given
            var msg = seedMessage(aliceId, "đã thu hồi");
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // when / then
            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/pin")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\": true}"))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("MESSAGE_RECALLED"));
            assertThat(pinRepo.findById(msg.getId())).isEmpty();
        }

        @Test
        @DisplayName("Thả cảm xúc vào tin đã thu hồi → 409 MESSAGE_RECALLED, không có cảm xúc nào được lưu")
        void reactToRecalledMessage_returns409() throws Exception {
            // given
            var msg = seedMessage(aliceId, "đã thu hồi");
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // when / then
            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/reactions/me")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\": \"👍\"}"))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("MESSAGE_RECALLED"));
            assertThat(reactionRepo.findByMessageIds(java.util.List.of(msg.getId()))).isEmpty();
        }

        @Test
        @DisplayName("Gỡ cảm xúc trên tin đã thu hồi → vẫn 200 (thu hồi đã tự dọn, gỡ là thao tác vô hại)")
        void removeReactionFromRecalledMessage_isAllowed() throws Exception {
            var msg = seedMessage(aliceId, "đã thu hồi");
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/reactions/me")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\": null}"))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Auth & permissions")
    class AuthAndPermissions {

        @Test
        @DisplayName("Caller != sender → 403 RECALL_FORBIDDEN (FR-009)")
        void nonSenderForbidden() throws Exception {
            var aliceMsg = seedMessage(aliceId, "Alice's message");

            mvc.perform(post("/api/chat/messages/" + aliceMsg.getId() + "/recall")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("RECALL_FORBIDDEN"));

            // Tin gốc KHÔNG bị recall
            var after = messageRepo.jdbcFindById(aliceMsg.getId()).orElseThrow();
            assertThat(after.isRecalled()).isFalse();
            assertThat(after.getText()).isEqualTo("Alice's message");
        }

        @Test
        @DisplayName("messageId không tồn tại → 404")
        void messageNotFound() throws Exception {
            mvc.perform(post("/api/chat/messages/m_doesnotexist/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void missingToken() throws Exception {
            var msg = seedMessage(aliceId, "x");
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("POST /api/chat/messages/recall/batch (multi-select)")
    class Batch {

        @Test
        @DisplayName("Recall nhiều tin của chính mình → 200 + tất cả text=null + publish mỗi tin 1 event")
        // FR-009, FR-010, FR-011
        void recallMultipleOwnMessages_succeeds() throws Exception {
            var m1 = seedMessage(aliceId, "tin 1");
            var m2 = seedMessage(aliceId, "tin 2");
            var m3 = seedMessage(aliceId, "tin 3");
            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(m1.getId(), m2.getId(), m3.getId())));

            mvc.perform(post("/api/chat/messages/recall/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.recalled.length()").value(3))
                    .andExpect(jsonPath("$.recalled[0].messageId").value(m1.getId()))
                    .andExpect(jsonPath("$.recalled[0].recalledAt").isNumber());

            for (var m : java.util.List.of(m1, m2, m3)) {
                var after = messageRepo.jdbcFindById(m.getId()).orElseThrow();
                assertThat(after.isRecalled()).isTrue();
                assertThat(after.getText()).isNull();
            }
            // Mỗi tin publish đúng 1 event message.recalled → tổng 3 event.
            verify(centrifugoClient, timeout(2000).times(3)).publish(
                    org.mockito.ArgumentMatchers.eq(dmChannel),
                    org.mockito.ArgumentMatchers.argThat(p ->
                            p instanceof java.util.Map<?, ?> m
                                    && "message.recalled".equals(m.get("type"))));
        }

        @Test
        @DisplayName("Batch chứa 1 tin của người khác → 403 RECALL_FORBIDDEN, KHÔNG tin nào bị recall (atomic)")
        // FR-009 — validate trước khi ghi, cả batch fail
        void batchWithForeignMessage_forbidden_recallsNothing() throws Exception {
            var mine = seedMessage(aliceId, "của Alice");
            var foreign = seedMessage(bobId, "của Bob");
            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(mine.getId(), foreign.getId())));

            mvc.perform(post("/api/chat/messages/recall/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("RECALL_FORBIDDEN"));

            assertThat(messageRepo.jdbcFindById(mine.getId()).orElseThrow().isRecalled())
                    .as("tin của Alice KHÔNG được recall vì batch fail atomic")
                    .isFalse();
            assertThat(messageRepo.jdbcFindById(foreign.getId()).orElseThrow().isRecalled())
                    .isFalse();
            org.mockito.Mockito.verifyNoInteractions(centrifugoClient);
        }

        @Test
        @DisplayName("Batch chứa messageId không tồn tại → 404, KHÔNG tin nào bị recall")
        void batchWithMissingMessage_notFound_recallsNothing() throws Exception {
            var mine = seedMessage(aliceId, "tồn tại");
            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(mine.getId(), "m_khongtontai")));

            mvc.perform(post("/api/chat/messages/recall/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));

            assertThat(messageRepo.jdbcFindById(mine.getId()).orElseThrow().isRecalled())
                    .isFalse();
        }

        @Test
        @DisplayName("Batch idempotent: tin đã recall lẫn tin mới → 200, tin đã recall giữ recalledAt cũ, chỉ publish tin mới")
        // FR-012
        void batchIdempotent_mixesRecalledAndFresh() throws Exception {
            var already = seedMessage(aliceId, "đã thu hồi");
            var fresh = seedMessage(aliceId, "chưa thu hồi");
            // recall trước 1 tin qua endpoint single
            mvc.perform(post("/api/chat/messages/" + already.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
            long alreadyRecalledAt = messageRepo.jdbcFindById(already.getId())
                    .orElseThrow().getRecalledAt().toEpochMilli();

            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(already.getId(), fresh.getId())));
            mvc.perform(post("/api/chat/messages/recall/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.recalled.length()").value(2));

            // tin đã recall giữ nguyên recalledAt (không publish lại) — tổng cộng
            // chỉ 2 event: 1 từ recall single trước đó + 1 từ tin fresh trong batch.
            assertThat(messageRepo.jdbcFindById(already.getId())
                    .orElseThrow().getRecalledAt().toEpochMilli())
                    .isEqualTo(alreadyRecalledAt);
            verify(centrifugoClient, timeout(2000).times(2)).publish(
                    org.mockito.ArgumentMatchers.eq(dmChannel),
                    org.mockito.ArgumentMatchers.argThat(p ->
                            p instanceof java.util.Map<?, ?> m
                                    && "message.recalled".equals(m.get("type"))));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void missingToken_returns401() throws Exception {
            var msg = seedMessage(aliceId, "x");
            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(msg.getId())));
            mvc.perform(post("/api/chat/messages/recall/batch")
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Thu hồi trong nhóm")
    class RoomRecall {

        private String carolId;
        private String carolToken;
        private ConversationEntity room;
        private String roomChannel;

        @BeforeEach
        void setUpRoom() {
            var carol = saveUser("carol", "Carol");
            carolId = carol.getId();
            carolToken = jwt.issue(carolId, "carol");

            room = saveRoomConversation(aliceId, bobId, carolId);
            roomChannel = "chat:room:" + room.getId();
        }

        @Test
        @DisplayName("Người gửi thu hồi tin của mình trong nhóm → 200 + text=null + publish lên kênh nhóm")
        void senderRecallsOwnRoomMessage_publishesOnRoomChannel() throws Exception {
            // given — Carol gửi một tin trong nhóm
            var msg = seedMessageIn(room, carolId, "text", "gửi nhầm nhóm");

            // when
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messageId").value(msg.getId()));

            // then — nội dung bị wipe và event bắn lên đúng kênh nhóm (không phải kênh DM)
            var after = messageRepo.jdbcFindById(msg.getId()).orElseThrow();
            assertThat(after.isRecalled()).isTrue();
            assertThat(after.getText()).isNull();

            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq(roomChannel),
                    org.mockito.ArgumentMatchers.argThat(payload ->
                            payload instanceof java.util.Map<?, ?> m
                                    && "message.recalled".equals(m.get("type"))
                                    && msg.getId().equals(m.get("messageId"))));
        }

        @Test
        @DisplayName("Thành viên khác thu hồi tin không phải của mình → 403 RECALL_FORBIDDEN")
        void otherMemberRecalls_returns403() throws Exception {
            var carolMsg = seedMessageIn(room, carolId, "text", "tin của Carol");

            mvc.perform(post("/api/chat/messages/" + carolMsg.getId() + "/recall")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("RECALL_FORBIDDEN"));

            assertThat(messageRepo.jdbcFindById(carolMsg.getId()).orElseThrow().isRecalled())
                    .as("tin của Carol không bị thành viên khác thu hồi")
                    .isFalse();
        }

        @Test
        @DisplayName("Người gửi đã rời nhóm → 403 NOT_A_MEMBER")
        void senderNoLongerMember_returns403() throws Exception {
            var carolMsg = seedMessageIn(room, carolId, "text", "tin trước khi rời nhóm");
            memberRepo.deleteById(new ConversationMemberEntity.Key(room.getId(), carolId));

            mvc.perform(post("/api/chat/messages/" + carolMsg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(messageRepo.jdbcFindById(carolMsg.getId()).orElseThrow().isRecalled()).isFalse();
        }

        @Test
        @DisplayName("Nhóm đã giải tán → 404")
        void roomSoftDeleted_returns404() throws Exception {
            var carolMsg = seedMessageIn(room, carolId, "text", "tin trong nhóm đã giải tán");
            room.setDeletedAt(Instant.now());
            conversationRepo.save(room);

            mvc.perform(post("/api/chat/messages/" + carolMsg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }

        @Test
        @DisplayName("Tin hệ thống → 409 RECALL_NOT_ALLOWED (sender_id chỉ là người gây ra biến cố)")
        void systemMessage_returns409() throws Exception {
            var systemMsg = seedMessageIn(room, aliceId, "system", "Alice đã thêm Carol vào nhóm");

            mvc.perform(post("/api/chat/messages/" + systemMsg.getId() + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("RECALL_NOT_ALLOWED"));

            assertThat(messageRepo.jdbcFindById(systemMsg.getId()).orElseThrow().isRecalled()).isFalse();
        }

        @Test
        @DisplayName("Tin bình chọn → 409 RECALL_NOT_ALLOWED (còn phiếu bầu của người khác)")
        void pollMessage_returns409() throws Exception {
            var pollMsg = seedMessageIn(room, carolId, "poll", "Trưa nay ăn gì?");

            mvc.perform(post("/api/chat/messages/" + pollMsg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("RECALL_NOT_ALLOWED"));

            assertThat(messageRepo.jdbcFindById(pollMsg.getId()).orElseThrow().isRecalled()).isFalse();
        }

        @Test
        @DisplayName("Cascade trong nhóm: xoá reactions + tự bỏ ghim + log pin event của nhóm")
        void roomRecall_cascadesReactionsAndPin() throws Exception {
            // given — tin của Carol có 2 cảm xúc và đang được Alice ghim
            var msg = seedMessageIn(room, carolId, "text", "tin có react + pin");
            reactionRepo.save(new MessageReactionEntity(msg.getId(), aliceId, "👍", Instant.now()));
            reactionRepo.save(new MessageReactionEntity(msg.getId(), bobId, "❤️", Instant.now()));
            pinRepo.save(new MessagePinEntity(msg.getId(), room.getId(), aliceId, Instant.now()));
            long pinEventCountBefore = pinEventRepo.count();

            // when
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk());

            // then
            assertThat(reactionRepo.findByMessageIds(java.util.List.of(msg.getId()))).isEmpty();
            assertThat(pinRepo.findById(msg.getId()))
                    .as("ghim trong nhóm phải tự gỡ khi tin gốc bị thu hồi")
                    .isEmpty();
            assertThat(pinEventRepo.count()).isEqualTo(pinEventCountBefore + 1);

            // Banner ghim của mọi thành viên cập nhật qua event pin trên kênh nhóm.
            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq(roomChannel),
                    org.mockito.ArgumentMatchers.argThat(payload ->
                            payload instanceof java.util.Map<?, ?> m
                                    && "pin".equals(m.get("type"))
                                    && "recall".equals(m.get("reason"))));
        }

        @Test
        @DisplayName("Thu hồi 2 lần trong nhóm → cùng recalledAt + chỉ 1 event")
        void roomRecall_isIdempotent() throws Exception {
            var msg = seedMessageIn(room, carolId, "text", "thu hồi 2 lần");

            var firstRes = mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk())
                    .andReturn();
            long firstRecalledAt = json.readTree(firstRes.getResponse().getContentAsString())
                    .get("recalledAt").asLong();

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/recall")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.recalledAt").value(firstRecalledAt));

            verify(centrifugoClient, timeout(2000).times(1)).publish(
                    org.mockito.ArgumentMatchers.eq(roomChannel),
                    org.mockito.ArgumentMatchers.argThat(p ->
                            p instanceof java.util.Map<?, ?> m
                                    && "message.recalled".equals(m.get("type"))));
        }

        @Test
        @DisplayName("Batch trộn tin DM và tin nhóm → mỗi tin publish lên đúng kênh của nó")
        void batchAcrossDmAndRoom_publishesOnBothChannels() throws Exception {
            var dmMsg = seedMessage(aliceId, "tin DM của Alice");
            var roomMsg = seedMessageIn(room, aliceId, "text", "tin nhóm của Alice");
            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(dmMsg.getId(), roomMsg.getId())));

            mvc.perform(post("/api/chat/messages/recall/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.recalled.length()").value(2));

            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq(dmChannel),
                    org.mockito.ArgumentMatchers.argThat(p ->
                            p instanceof java.util.Map<?, ?> m
                                    && dmMsg.getId().equals(m.get("messageId"))));
            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq(roomChannel),
                    org.mockito.ArgumentMatchers.argThat(p ->
                            p instanceof java.util.Map<?, ?> m
                                    && roomMsg.getId().equals(m.get("messageId"))));
        }

        @Test
        @DisplayName("Batch chứa tin hệ thống → 409, KHÔNG tin nào bị thu hồi (atomic)")
        void batchWithSystemMessage_failsAtomically() throws Exception {
            var ownMsg = seedMessageIn(room, aliceId, "text", "tin thường của Alice");
            var systemMsg = seedMessageIn(room, aliceId, "system", "Alice đã tạo nhóm");
            var body = json.writeValueAsString(Map.of(
                    "messageIds", java.util.List.of(ownMsg.getId(), systemMsg.getId())));

            mvc.perform(post("/api/chat/messages/recall/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON).content(body))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("RECALL_NOT_ALLOWED"));

            assertThat(messageRepo.jdbcFindById(ownMsg.getId()).orElseThrow().isRecalled())
                    .as("tin hợp lệ trong batch cũng không được thu hồi khi batch fail")
                    .isFalse();
            org.mockito.Mockito.verifyNoInteractions(centrifugoClient);
        }
    }

}
