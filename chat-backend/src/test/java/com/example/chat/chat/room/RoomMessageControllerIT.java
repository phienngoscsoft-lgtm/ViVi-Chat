package com.example.chat.chat.room;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.bookmark.MessageBookmarkEntity;
import com.example.chat.chat.bookmark.MessageBookmarkRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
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
import java.util.Map;
import java.util.UUID;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 014 — IT cho RoomMessageController (POST/GET /api/rooms/{id}/messages).
 * Phủ: text message gửi+nhận, non-member 403, history pagination, URL extract,
 * soft-deleted room 404.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomMessageControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageBookmarkRepository bookmarkRepo;
    /** Mock CentrifugoClient để test không phụ thuộc Centrifugo server thật. */
    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity alice;
    private UserEntity bob;
    private UserEntity dave; // non-member
    private String aliceToken;
    private String bobToken;
    private String daveToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        messageRepo.deleteAll();
        bookmarkRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        alice = saveUser("alice014m", "Alice");
        bob   = saveUser("bob014m", "Bob");
        var carol = saveUser("carol014m", "Carol");
        dave  = saveUser("dave014m", "Dave");
        aliceToken = jwt.issue(alice.getId(), alice.getUsername());
        bobToken   = jwt.issue(bob.getId(), bob.getUsername());
        daveToken  = jwt.issue(dave.getId(), dave.getUsername());

        // Tạo room Alice/Bob/Carol qua repository trực tiếp (không qua HTTP để giảm noise log).
        var now = Instant.now();
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                ConversationEntity.TYPE_ROOM, null, "Nhóm test", alice.getId(), now);
        conversationRepo.save(room);
        roomId = room.getId();
        memberRepo.save(new ConversationMemberEntity(roomId, alice.getId(),
                ConversationMemberEntity.ROLE_ADMIN, now));
        memberRepo.save(new ConversationMemberEntity(roomId, bob.getId(),
                ConversationMemberEntity.ROLE_MEMBER, now));
        memberRepo.save(new ConversationMemberEntity(roomId, carol.getId(),
                ConversationMemberEntity.ROLE_MEMBER, now));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/rooms/{id}/messages — gửi tin trong nhóm")
    class SendMessage {

        @Test
        @DisplayName("Member gửi tin text → 200 + tin lưu DB + URL extracted nếu có")
        void send_textMessage_persistedAndUrlExtracted() throws Exception {
            // FR-006, FR-013 (URL extract reuse từ feature 013)
            var body = """
                { "text": "Xin chào https://example.com nhé", "clientMessageId": "%s" }
                """.formatted(UUID.randomUUID());

            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("text"))
                    .andExpect(jsonPath("$.from").value(alice.getId()))
                    .andExpect(jsonPath("$.to").value(roomId)); // Room → to = roomId

            var saved = messageRepo.findAll();
            assertThat(saved).hasSize(1);
            var msg = saved.get(0);
            assertThat(msg.getConversationId()).isEqualTo(roomId);
            assertThat(msg.isHasUrl()).isTrue();
            assertThat(msg.getFirstUrl()).isEqualTo("https://example.com");
        }

        @Test
        @DisplayName("Payload tin nhóm kèm senderName = display name người gửi (cho preview danh sách chat)")
        void send_roomMessage_payloadIncludesSenderDisplayName() throws Exception {
            // given — Alice (display name "Alice") gửi tin vào nhóm
            var body = """
                { "text": "gọi cái gì đấy", "clientMessageId": "%s" }
                """.formatted(UUID.randomUUID());

            // when
            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then — payload broadcast phải mang display name, không phải user id thô
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.senderName").value("Alice"));
        }

        @Test
        @DisplayName("Người gửi CÓ avatar → payload tin nhóm kèm senderAvatar (cho thông báo hệ thống)")
        void send_senderHasAvatar_payloadIncludesSenderAvatar() throws Exception {
            // Feature 032 FR-003 — thông báo tin nhóm phải hiện mặt NGƯỜI GỬI. Khi
            // thông báo nổi lên, client thường không mở nhóm đó nên không có sẵn
            // danh sách thành viên trong bộ nhớ; avatar phải đi kèm payload.
            // given — Alice đã đặt avatar
            alice.setAvatarBaseKey("11111111-2222-3333-4444-555555555555");
            alice.setAvatarMime("image/jpeg");
            userJpa.save(alice);
            var body = """
                { "text": "ai rảnh không", "clientMessageId": "%s" }
                """.formatted(UUID.randomUUID());

            // when
            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then — đủ 4 size, đúng scope "user" và base key của Alice
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.senderAvatar.smallUrl")
                            .value(org.hamcrest.Matchers.containsString(
                                    "/user/11111111-2222-3333-4444-555555555555/")))
                    .andExpect(jsonPath("$.senderAvatar.mediumUrl").exists())
                    .andExpect(jsonPath("$.senderAvatar.largeUrl").exists())
                    .andExpect(jsonPath("$.senderAvatar.xlargeUrl").exists());
        }

        @Test
        @DisplayName("Người gửi CHƯA có avatar → payload không có senderAvatar (client tự render mặc định)")
        void send_senderWithoutAvatar_payloadHasNoSenderAvatar() throws Exception {
            // Feature 032 FR-007 — thiếu avatar là trạng thái hợp lệ, không phải lỗi:
            // client rơi về ảnh mặc định chứ payload không mang DTO rỗng.
            var body = """
                { "text": "chưa có ảnh", "clientMessageId": "%s" }
                """.formatted(UUID.randomUUID());

            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.senderName").value("Bob"))
                    .andExpect(jsonPath("$.senderAvatar").doesNotExist());
        }

        @Test
        @DisplayName("Non-member gửi tin → 403 NOT_A_MEMBER")
        void send_nonMember_returns403() throws Exception {
            // FR-008, FR-023: verify membership chặn ở backend
            var body = "{ \"text\": \"hack\" }";

            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + daveToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(messageRepo.findAll()).as("tin của non-member KHÔNG được lưu")
                    .isEmpty();
        }

        @Test
        @DisplayName("Idempotent clientMessageId → trả tin cũ, không tạo duplicate")
        void send_idempotentClientMessageId_returnsExisting() throws Exception {
            String clientMsgId = UUID.randomUUID().toString();
            var body = """
                { "text": "ping", "clientMessageId": "%s" }
                """.formatted(clientMsgId);

            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk());
            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk());

            assertThat(messageRepo.findAll())
                    .as("idempotency theo clientMessageId — chỉ 1 row trong DB")
                    .hasSize(1);
        }

        @Test
        @DisplayName("Room đã soft-delete → 404 Room not found")
        void send_softDeletedRoom_returns404() throws Exception {
            var room = conversationRepo.findById(roomId).orElseThrow();
            room.setDeletedAt(Instant.now());
            conversationRepo.save(room);

            var body = "{ \"text\": \"ping\" }";
            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Empty body — không text/attachment/sticker/contact → 400 EMPTY_MESSAGE")
        void send_emptyBody_returns400() throws Exception {
            var body = "{ }";
            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("EMPTY_MESSAGE"));
        }
    }

    @Nested
    @DisplayName("GET /api/rooms/{id}/messages — history")
    class History {

        @Test
        @DisplayName("Member load history → trả list theo created_at DESC")
        void history_asMember_returnsMessagesDesc() throws Exception {
            // Gửi 3 tin
            for (int i = 0; i < 3; i++) {
                var clientId = UUID.randomUUID().toString();
                var body = """
                    { "text": "msg %d", "clientMessageId": "%s" }
                    """.formatted(i, clientId);
                mvc.perform(post("/api/rooms/" + roomId + "/messages")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body));
                Thread.sleep(5); // đảm bảo created_at khác nhau
            }

            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(3))
                    .andExpect(jsonPath("$[0].text").value("msg 2")); // newest first
        }

        @Test
        @DisplayName("Tin đã có biểu cảm → history trả kèm reactions (mở lại nhóm vẫn thấy)")
        void history_messageWithReaction_includesReactions() throws Exception {
            // given — alice gửi 1 tin, bob thả 👍 lên tin đó
            var messageId = "m_react_1";
            messageRepo.save(new MessageEntity(
                    messageId, roomId, alice.getId(),
                    "client_react_1", "text", "tin có biểu cảm", Instant.now()));

            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{ \"emoji\": \"👍\" }"))
                    .andExpect(status().isOk());

            // when / then — history phải mang theo reaction, không phải list rỗng
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].id").value(messageId))
                    .andExpect(jsonPath("$[0].reactions.length()").value(1))
                    .andExpect(jsonPath("$[0].reactions[0].userId").value(bob.getId()))
                    .andExpect(jsonPath("$[0].reactions[0].emoji").value("👍"));
        }

        @Test
        @DisplayName("Non-member load history → 403")
        void history_asNonMember_returns403() throws Exception {
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + daveToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        @Test
        @DisplayName("Pagination với before cursor → trả tin cũ hơn cursor")
        void history_withBeforeCursor_returnsOlderMessages() throws Exception {
            // Tạo 3 tin tăng dần created_at
            for (int i = 0; i < 3; i++) {
                Thread.sleep(10);
                var msg = new MessageEntity(
                        "m_test_" + i,
                        roomId, alice.getId(),
                        "client_" + i, "text", "msg " + i, Instant.now());
                messageRepo.save(msg);
            }

            // Lấy tin newest để biết createdAt
            var all = messageRepo.findAll().stream()
                    .sorted((a, b) -> b.getCreatedAt().compareTo(a.getCreatedAt()))
                    .toList();
            long beforeCursor = all.get(0).getCreatedAt().toEpochMilli(); // newest

            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .param("before", String.valueOf(beforeCursor))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(2)); // 2 tin cũ hơn newest
        }

        @Test
        @DisplayName("Pagination với message ID cursor cho tin nhắn cùng millisecond timestamp")
        void history_withMessageIdCursor_sameTimestamp() throws Exception {
            Instant now = Instant.now();
            var m1 = new MessageEntity("m_test_1", roomId, alice.getId(), "client_1", "text", "msg-1", now);
            var m2 = new MessageEntity("m_test_2", roomId, alice.getId(), "client_2", "text", "msg-2", now);
            var m3 = new MessageEntity("m_test_3", roomId, alice.getId(), "client_3", "text", "msg-3", now);
            messageRepo.save(m1);
            messageRepo.save(m2);
            messageRepo.save(m3);

            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .param("before", "m_test_2")
                            .param("limit", "2")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(1))
                    .andExpect(jsonPath("$[0].text").value("msg-1"));
        }

        @Test
        @DisplayName("Nhảy tới tin: until = tin cũ nhất → MỘT request trả liền mạch tới tin mới nhất")
        void history_withUntilCursor_returnsWindowUpToNewest() throws Exception {
            // given — 4 tin tăng dần
            for (int i = 0; i < 4; i++) {
                Thread.sleep(5);
                messageRepo.save(new MessageEntity(
                        "m_jump_" + i, roomId, alice.getId(),
                        "client_jump_" + i, "text", "msg-" + i, Instant.now()));
            }

            // when / then — mốc là tin cũ nhất ⇒ đủ 4 tin, mới → cũ
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .param("until", "m_jump_0")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(4))
                    .andExpect(jsonPath("$[0].text").value("msg-3"))
                    .andExpect(jsonPath("$[3].text").value("msg-0"));
        }

        @Test
        @DisplayName("Nhảy tới tin: until = tin ở giữa → không kéo theo tin cũ hơn mốc")
        void history_withUntilCursor_stopsAtAnchor() throws Exception {
            for (int i = 0; i < 4; i++) {
                Thread.sleep(5);
                messageRepo.save(new MessageEntity(
                        "m_jump_" + i, roomId, alice.getId(),
                        "client_jump_" + i, "text", "msg-" + i, Instant.now()));
            }

            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .param("until", "m_jump_2")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(2))
                    .andExpect(jsonPath("$[0].text").value("msg-3"))
                    .andExpect(jsonPath("$[1].text").value("msg-2"));
        }

        @Test
        @DisplayName("Nhảy tới tin: until trỏ tin không tồn tại → 404")
        void history_withUnknownUntil_returns404() throws Exception {
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .param("until", "m_khong_ton_tai")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("History tin nhắn có bookmark bởi user hiện tại → returns isBookmarked = true cho tin được bookmark")
        void history_includesBookmarkStatus() throws Exception {
            // 1. Tạo tin nhắn
            var msg = new MessageEntity(
                    "m_test_bookmark",
                    roomId, alice.getId(),
                    "client_bookmark", "text", "tin này được bookmark", Instant.now());
            messageRepo.save(msg);

            // 2. Bookmark tin nhắn bởi Bob
            bookmarkRepo.save(new MessageBookmarkEntity(bob.getId(), msg.getId(), Instant.now()));

            // 3. Bob load history -> isBookmarked của tin đó phải là true
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].id").value(msg.getId()))
                    .andExpect(jsonPath("$[0].isBookmarked").value(true));

            // 4. Alice load history -> isBookmarked của tin đó phải là false (vì Alice chưa bookmark)
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].id").value(msg.getId()))
                    .andExpect(jsonPath("$[0].isBookmarked").value(false));
        }
    }

    @Nested
    @DisplayName("@mention trong nhóm — lưu theo userId + trả về payload")
    class Mention {

        @Test
        @DisplayName("Nhắc 1 thành viên hợp lệ → payload.mentionedUserIds = [userId] + lưu metadata")
        void send_mentionValidMember_persistedAndInPayload() throws Exception {
            // given — Alice nhắc Bob
            var body = """
                { "text": "chào @Bob nhé", "clientMessageId": "%s", "mentionedUserIds": ["%s"] }
                """.formatted(UUID.randomUUID(), bob.getId());

            // when
            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then — payload mang đúng userId được nhắc
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mentionedUserIds.length()").value(1))
                    .andExpect(jsonPath("$.mentionedUserIds[0]").value(bob.getId()))
                    .andExpect(jsonPath("$.mentionsAll").value(false));

            // và lưu vào metadata (bền khi đổi tên hiển thị)
            var saved = messageRepo.findAll().get(0);
            assertThat(saved.getMentionedUserIds()).containsExactly(bob.getId());
        }

        @Test
        @DisplayName("Nhắc cả nhóm (@All) → payload.mentionsAll = true")
        void send_mentionAll_setsMentionsAllFlag() throws Exception {
            var body = """
                { "text": "@All họp nào", "clientMessageId": "%s", "mentionsAll": true }
                """.formatted(UUID.randomUUID());

            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mentionsAll").value(true));
        }

        @Test
        @DisplayName("Lọc userId không tồn tại và chính người gửi → chỉ giữ member hợp lệ")
        void send_mentionInvalidAndSelf_filtered() throws Exception {
            // given — danh sách gồm: Bob (hợp lệ), user rác, và Alice (tự nhắc mình)
            var body = """
                { "text": "test @Bob", "clientMessageId": "%s",
                  "mentionedUserIds": ["%s", "u_khongton_tai", "%s"] }
                """.formatted(UUID.randomUUID(), bob.getId(), alice.getId());

            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then — chỉ còn Bob
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mentionedUserIds.length()").value(1))
                    .andExpect(jsonPath("$.mentionedUserIds[0]").value(bob.getId()));
        }

        @Test
        @DisplayName("Tin không có mention → payload.mentionedUserIds rỗng, mentionsAll=false")
        void send_noMention_emptyMentions() throws Exception {
            var body = """
                { "text": "tin thường", "clientMessageId": "%s" }
                """.formatted(UUID.randomUUID());

            MvcResult async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mentionedUserIds.length()").value(0))
                    .andExpect(jsonPath("$.mentionsAll").value(false));
        }
    }

    @Nested
    @DisplayName("GET /api/rooms/{id}/messages — danh tính người gửi trong lịch sử")
    class SenderIdentityInHistory {

        @Test
        @DisplayName("Người gửi đã rời nhóm → payload kèm senderName để client không hiện userId thô")
        void history_senderLeftRoom_payloadCarriesSenderName() throws Exception {
            // given — Bob gửi một tin rồi rời nhóm
            var bobMessage = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    roomId, bob.getId(), null,
                    MessageContentType.TEXT, "xin chào", Instant.now());
            messageRepo.jdbcSave(bobMessage);
            memberRepo.deleteById(new ConversationMemberEntity.Key(roomId, bob.getId()));

            // when / then — client không còn tra được tên Bob từ danh sách thành viên
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].from").value(bob.getId()))
                    .andExpect(jsonPath("$[0].senderName").value("Bob"))
                    // Không còn trong danh sách thành viên → client cũng mất cả
                    // ảnh đại diện, nên payload phải mang luôn khoá avatar.
                    .andExpect(jsonPath("$[0].senderRole").doesNotExist());
        }

        @Test
        @DisplayName("Người gửi còn trong nhóm → không đính senderName, client tra danh sách thành viên")
        void history_senderStillMember_noRedundantSenderName() throws Exception {
            // given — Alice vẫn là thành viên
            var aliceMessage = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    roomId, alice.getId(), null,
                    MessageContentType.TEXT, "tin của trưởng nhóm", Instant.now());
            messageRepo.jdbcSave(aliceMessage);

            // when / then — vai trò vẫn về, tên thì không cần
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].senderRole").value("admin"))
                    .andExpect(jsonPath("$[0].senderName").doesNotExist());
        }
    }
}
