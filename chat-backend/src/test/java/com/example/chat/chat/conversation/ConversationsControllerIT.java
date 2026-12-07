package com.example.chat.chat.conversation;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import org.mockito.ArgumentCaptor;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class ConversationsControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private UserNicknameRepository nicknameRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        deleteAllChatData();

        var alice = saveUser("alice", "Alice Nguyễn");
        aliceId = alice.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    /**
     * Dọn cả sau mỗi test, không chỉ trước: hội thoại còn sót tham chiếu tới
     * users qua {@code conversations_created_by_fkey}, nên test class chạy sau
     * mà gọi {@code userJpa.deleteAll()} sẽ vỡ vì khoá ngoại.
     */
    @AfterEach
    void tearDown() {
        deleteAllChatData();
    }

    private void deleteAllChatData() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforconvtests0000000000000000000000000000000",
                displayName, Instant.now()));
    }

    /** Tạo cuộc DM Alice ↔ peer với 1 tin nhắn cuối cho seed test. */
    private void seedDmWithMessage(String peerUsername, String peerDisplay, String text,
                                    boolean senderIsAlice, Instant when) {
        seedDmWithTypedMessage(peerUsername, peerDisplay, text, "text", senderIsAlice, when);
    }

    private void seedDmWithTypedMessage(String peerUsername, String peerDisplay, String text,
                                         String contentType, boolean senderIsAlice, Instant when) {
        var peer = saveUser(peerUsername, peerDisplay);
        var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                "dm", dmKey, null, aliceId, when.minusSeconds(60));
        conversationRepo.save(conv);
        jdbc.update("UPDATE conversations SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(when.minusSeconds(60)), conv.getId());
        
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", when.minusSeconds(60)));
        jdbc.update("UPDATE conversation_members SET joined_at = ? WHERE conversation_id = ? AND user_id = ?", java.sql.Timestamp.from(when.minusSeconds(60)), conv.getId(), aliceId);
        
        memberRepo.save(new ConversationMemberEntity(conv.getId(), peer.getId(), "member", when.minusSeconds(60)));
        jdbc.update("UPDATE conversation_members SET joined_at = ? WHERE conversation_id = ? AND user_id = ?", java.sql.Timestamp.from(when.minusSeconds(60)), conv.getId(), peer.getId());
        
        var msg = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                conv.getId(),
                senderIsAlice ? aliceId : peer.getId(),
                null, contentType, text, when);
        messageRepo.save(msg);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(when), msg.getId());
    }

    @Nested
    @DisplayName("GET /api/conversations — Empty")
    class Empty {

        @Test
        @DisplayName("User chưa có cuộc DM nào → items rỗng (FR-014)")
        void emptyList() throws Exception {
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }
    }

    @Nested
    @DisplayName("GET /api/conversations — Happy")
    class Happy {

        @Test
        @DisplayName("3 cuộc DM với thời gian tin cuối khác nhau → order desc theo ts (FR-010)")
        void sortedDescByLastMessage() throws Exception {
            var now = Instant.now();
            seedDmWithMessage("bob", "Bob Trần", "msg from bob", false, now.minusSeconds(3600));
            seedDmWithMessage("carol", "Carol Lê", "msg from alice", true, now);
            seedDmWithMessage("dave", "Dave Phạm", "msg from dave", false, now.minusSeconds(1800));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(3))
                    .andExpect(jsonPath("$.items[0].peer.username").value("carol"))
                    .andExpect(jsonPath("$.items[1].peer.username").value("dave"))
                    .andExpect(jsonPath("$.items[2].peer.username").value("bob"));
        }

        @Test
        @DisplayName("Cờ senderIsMe đúng dấu: true khi viewer là người gửi, false khi peer gửi")
        void senderIsMeFlag() throws Exception {
            seedDmWithMessage("bob", "Bob Trần", "from bob", false, Instant.now());
            seedDmWithMessage("carol", "Carol Lê", "from alice", true, Instant.now().plusSeconds(10));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    // Carol mới nhất (alice gửi) → senderIsMe = true
                    .andExpect(jsonPath("$.items[0].peer.username").value("carol"))
                    .andExpect(jsonPath("$.items[0].lastMessage.senderIsMe").value(true))
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value("from alice"))
                    // Bob → senderIsMe = false
                    .andExpect(jsonPath("$.items[1].peer.username").value("bob"))
                    .andExpect(jsonPath("$.items[1].lastMessage.senderIsMe").value(false));
        }

        @Test
        @DisplayName("Tin cuối là sticker (text rỗng) → trả contentType='sticker' để client dựng nhãn preview")
        void returnsContentTypeForNonTextLastMessage() throws Exception {
            // given — tin cuối là sticker, text rỗng như khi client gửi sticker
            seedDmWithTypedMessage("bob", "Bob Trần", "", "sticker", true, Instant.now());

            // when / then — server phải kèm contentType để FE hiển thị "[Sticker]"
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].lastMessage.contentType").value("sticker"))
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value(""));
        }

        @Test
        @DisplayName("Tin cuối có nhắc tên → xem trước hiện TÊN người, không phải chuỗi <@userId>")
        void resolvesMentionReferenceInPreview() throws Exception {
            // given — tin cuối nhắc chính Alice, lưu dạng tham chiếu như client gửi
            seedDmWithMessage("bob", "Bob Trần", "<@" + aliceId + "> xem giúp nhé",
                    false, Instant.now());

            // when / then — dòng xem trước là chỗ người dùng nhìn thấy đầu tiên,
            // tham chiếu thô lọt ra đây là lỗi thấy ngay ở màn danh sách.
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].lastMessage.text")
                            .value("@Alice Nguyễn xem giúp nhé"));
        }

        @Test
        @DisplayName("Người xem đã đặt tên gợi nhớ → xem trước dùng TÊN GỢI NHỚ, không phải tên hiển thị")
        void preferNicknameOverDisplayNameInPreview() throws Exception {
            // given — Bob nhắc Alice; Alice gọi Bob là "Sếp" nhưng ở đây tên
            // trong lượt nhắc là của chính Alice, nên đặt tên gợi nhớ cho Alice
            // dưới góc nhìn... chính Alice không đặt cho mình được, nên dùng Bob:
            // Bob nhắc chính mình để lượt nhắc trỏ tới người Alice có tên gợi nhớ.
            seedDmWithMessage("bob", "Bob Trần", "placeholder", false, Instant.now());
            var bobId = userJpa.findByUsernameIgnoreCase("bob").orElseThrow().getId();
            nicknameRepo.save(new UserNicknameEntity(aliceId, bobId, "Sếp Bob"));
            jdbc.update("UPDATE messages SET text = ? WHERE text = ?",
                    "<@" + bobId + "> xem giúp nhé", "placeholder");

            // when / then
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].lastMessage.text")
                            .value("@Sếp Bob xem giúp nhé"));
        }

        @Test
        @DisplayName("Tin cuối là text → contentType='text'")
        void returnsTextContentTypeForTextMessage() throws Exception {
            seedDmWithMessage("bob", "Bob Trần", "xin chào", false, Instant.now());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].lastMessage.contentType").value("text"));
        }

        @Test
        @DisplayName("Text dài > 200 ký tự bị cắt ở server đúng 200 (FR-012)")
        void truncatesLongText() throws Exception {
            String longText = "a".repeat(300);
            seedDmWithMessage("bob", "Bob Trần", longText, true, Instant.now());

            var result = mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andReturn();
            var root = json.readTree(result.getResponse().getContentAsString());
            var text = root.get("items").get(0).get("lastMessage").get("text").asText();
            org.assertj.core.api.Assertions.assertThat(text).hasSize(200);
        }

        @Test
        @DisplayName("Trả PeerInfo chính xác — id/username/displayName của người đối thoại")
        void returnsPeerInfo() throws Exception {
            seedDmWithMessage("bob", "Bob Trần", "hi", false, Instant.now());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].peer.id").exists())
                    .andExpect(jsonPath("$.items[0].peer.username").value("bob"))
                    .andExpect(jsonPath("$.items[0].peer.displayName").value("Bob Trần"))
                    .andExpect(jsonPath("$.items[0].conversationId").isString());
        }

        @Test
        @DisplayName("Peer đã có avatar → trả cả ở peer.avatar (màn chọn người chỉ cầm peer)")
        void peerCarriesAvatar() throws Exception {
            // given — DM với người đã đặt avatar
            seedDmWithMessage("bobavatar", "Bob Ảnh", "hi", false, Instant.now());
            var bob = userJpa.findByUsernameIgnoreCase("bobavatar").orElseThrow();
            bob.setAvatarBaseKey("base-key-bob");
            bob.setAvatarMime("image/jpeg");
            userJpa.save(bob);

            // when / then — avatar có ở CẢ hai chỗ: cấp hội thoại và trong peer
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].avatar.mediumUrl")
                            .value("http://localhost:9000/avatars-test/user/base-key-bob/128.jpg"))
                    .andExpect(jsonPath("$.items[0].peer.avatar.mediumUrl")
                            .value("http://localhost:9000/avatars-test/user/base-key-bob/128.jpg"));
        }

        @Test
        @DisplayName("Peer chưa đặt avatar → peer.avatar = null (client vẽ chữ cái đầu)")
        void peerWithoutAvatarStaysNull() throws Exception {
            seedDmWithMessage("bobplain", "Bob Trơn", "hi", false, Instant.now());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].peer.avatar").doesNotExist());
        }
    }

    @Nested
    @DisplayName("GET /api/conversations — Filter")
    class Filter {

        @Test
        @DisplayName("Hội thoại được tạo nhưng chưa có tin nhắn → KHÔNG xuất hiện (FR-011)")
        void hidesEmptyConversation() throws Exception {
            // Tạo conv + members nhưng KHÔNG tạo message
            var bob = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, bob.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, Instant.now());
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), bob.getId(), "member", Instant.now()));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Hội thoại mà tin nhắn duy nhất đã bị soft-delete → KHÔNG xuất hiện")
        void hidesAllDeletedConversation() throws Exception {
            var bob = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, bob.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, Instant.now());
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), bob.getId(), "member", Instant.now()));

            var msg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), aliceId, null, "text", "deleted", Instant.now());
            messageRepo.save(msg);

            // Soft-delete: set deleted_at qua JdbcTemplate (entity không expose setter)
            jdbc.update("update messages set deleted_at = now() where id = ?", msg.getId());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }
    }

    @Nested
    @DisplayName("GET /api/conversations — Auth")
    class Auth {

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void missingToken() throws Exception {
            mvc.perform(get("/api/conversations"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("GET /api/conversations — Feature 014 group rooms")
    class Rooms {

        @Test
        @DisplayName("Room vừa tạo (có welcome message) xuất hiện trong list với type=room + name + memberCount")
        void freshlyCreatedRoom_appearsInList() throws Exception {
            // FR-005, FR-019: ROOM phải xuất hiện ngay sau khi tạo (welcome
            // message backend tự insert đảm bảo INNER JOIN LATERAL messages
            // trả được row).
            var bob = saveUser("bob", "Bob");
            var carol = saveUser("carol", "Carol");
            var now = Instant.now();
            var room = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "room", null, "Nhóm test", aliceId, now);
            conversationRepo.save(room);
            memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId, "admin", now));
            memberRepo.save(new ConversationMemberEntity(room.getId(), bob.getId(), "member", now));
            memberRepo.save(new ConversationMemberEntity(room.getId(), carol.getId(), "member", now));
            // Welcome message (mô phỏng RoomService.persistRoom)
            messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    room.getId(), aliceId, null, "text",
                    "Nhóm đã được tạo", now));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].type").value("room"))
                    .andExpect(jsonPath("$.items[0].name").value("Nhóm test"))
                    .andExpect(jsonPath("$.items[0].memberCount").value(3))
                    .andExpect(jsonPath("$.items[0].peer").doesNotExist())
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value("Nhóm đã được tạo"))
                    // Sender = chính alice (creator) → senderIsMe=true → FE
                    // render "Bạn: …", lastMessageSenderDisplayName=null.
                    .andExpect(jsonPath("$.items[0].lastMessage.senderIsMe").value(true));
        }

        @Test
        @DisplayName("Room soft-deleted (deleted_at != null) KHÔNG xuất hiện trong list")
        void softDeletedRoom_hidden() throws Exception {
            var bob = saveUser("bob2", "Bob 2");
            var now = Instant.now();
            var room = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "room", null, "Nhóm đã xoá", aliceId, now);
            room.setDeletedAt(now);
            conversationRepo.save(room);
            memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId, "admin", now));
            memberRepo.save(new ConversationMemberEntity(room.getId(), bob.getId(), "member", now));
            messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    room.getId(), aliceId, null, "text", "xin chào", now));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("DM + Room cùng tồn tại → trả cả 2, mỗi conversation đúng type")
        void mixedDmAndRoom_bothReturned() throws Exception {
            // 1 DM Alice-Bob
            seedDmWithMessage("bob3", "Bob 3", "hello bob", true, Instant.now());
            // 1 Room có Alice
            var dave = saveUser("dave3", "Dave 3");
            var now = Instant.now();
            var room = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "room", null, "Mixed", aliceId, now);
            conversationRepo.save(room);
            memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId, "admin", now));
            memberRepo.save(new ConversationMemberEntity(room.getId(), dave.getId(), "member", now));
            messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    room.getId(), aliceId, null, "text",
                    "Nhóm đã được tạo", now));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2));
        }

        @Test
        @DisplayName("Vừa được thêm vào nhóm đã có 6 tin cũ → unreadCount = 1 (chỉ tin hệ thống 'đã thêm')")
        void newlyAddedMember_unreadCountsOnlyMessagesSinceJoin() throws Exception {
            // given — Bob có nhóm với 6 tin cũ, nhóm để mặc định CHO PHÉP đọc
            // lịch sử (không có hàng room_settings). Alice được thêm vào lúc
            // joinedAt, kèm tin hệ thống do Bob tạo.
            var bob = saveUser("bob_history", "Bob History");
            var joinedAt = Instant.now();
            var roomId = seedRoomWithOldMessages(bob.getId(), "Nhóm nhiều lịch sử", 6, joinedAt);
            addMemberAt(roomId, aliceId, joinedAt);
            saveMessageAt(roomId, bob.getId(), "system",
                    "<@" + bob.getId() + "> đã thêm <@" + aliceId + ">", joinedAt.plusSeconds(1));

            // when / then — 6 tin trước khi tham gia KHÔNG phải tin chưa đọc của Alice
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].unreadCount").value(1));
        }

        @Test
        @DisplayName("Thành viên mới nhận thêm 2 tin sau khi tham gia → unreadCount = 3")
        void newlyAddedMember_countsMessagesArrivingAfterJoin() throws Exception {
            var bob = saveUser("bob_after_join", "Bob After Join");
            var joinedAt = Instant.now();
            var roomId = seedRoomWithOldMessages(bob.getId(), "Nhóm vẫn đang nói chuyện", 6, joinedAt);
            addMemberAt(roomId, aliceId, joinedAt);
            saveMessageAt(roomId, bob.getId(), "system",
                    "<@" + bob.getId() + "> đã thêm <@" + aliceId + ">", joinedAt.plusSeconds(1));
            saveMessageAt(roomId, bob.getId(), "text", "chào Alice", joinedAt.plusSeconds(2));
            saveMessageAt(roomId, bob.getId(), "text", "vào nhóm vui nhé", joinedAt.plusSeconds(3));

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].unreadCount").value(3));
        }

        /** Nhóm của {@code ownerId} với {@code oldMessageCount} tin gửi TRƯỚC {@code joinedAt}. */
        private String seedRoomWithOldMessages(String ownerId, String name,
                                               int oldMessageCount, Instant joinedAt) {
            var room = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "room", null, name, ownerId, joinedAt.minusSeconds(3600));
            conversationRepo.save(room);
            addMemberAt(room.getId(), ownerId, joinedAt.minusSeconds(3600));
            for (int i = 0; i < oldMessageCount; i++) {
                saveMessageAt(room.getId(), ownerId, "text", "tin cũ " + i,
                        joinedAt.minusSeconds(3600L - i));
            }
            return room.getId();
        }

        /** joined_at là cột insertable=false nên phải ép qua SQL mới seed được mốc tham gia. */
        private void addMemberAt(String roomId, String userId, Instant joinedAt) {
            memberRepo.save(new ConversationMemberEntity(roomId, userId, "member", joinedAt));
            jdbc.update("UPDATE conversation_members SET joined_at = ? "
                            + "WHERE conversation_id = ? AND user_id = ?",
                    java.sql.Timestamp.from(joinedAt), roomId, userId);
        }

        private void saveMessageAt(String roomId, String senderId, String contentType,
                                   String text, Instant createdAt) {
            var msg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    roomId, senderId, null, contentType, text, createdAt);
            messageRepo.save(msg);
            jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?",
                    java.sql.Timestamp.from(createdAt), msg.getId());
        }
    }

    @Nested
    @DisplayName("POST /api/conversations/read-all")
    class MarkAllAsRead {

        @Test
        @DisplayName("Đánh dấu đã đọc tất cả → unread count của tất cả hội thoại về 0")
        void markAllAsRead_clearsAllUnreadCounts() throws Exception {
            var now = Instant.now();
            seedDmWithMessage("bob", "Bob Trần", "msg from bob", false, now.minusSeconds(10));
            seedDmWithMessage("carol", "Carol Lê", "msg from carol", false, now);

            // Kiểm tra trước khi đánh dấu là đã đọc (nên có unreadCount = 1 cho mỗi cuộc trò chuyện)
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].unreadCount").value(1))
                    .andExpect(jsonPath("$.items[1].unreadCount").value(1));

            // Gọi API đánh dấu đã đọc tất cả
            mvc.perform(post("/api/conversations/read-all").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // Kiểm tra lại (unreadCount nên về 0)
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].unreadCount").value(0))
                    .andExpect(jsonPath("$.items[1].unreadCount").value(0));
        }

        @Test
        @DisplayName("Thiếu Authorization header khi gọi /read-all → 401 UNAUTHENTICATED")
        void missingToken() throws Exception {
            mvc.perform(post("/api/conversations/read-all"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("POST /api/conversations/{conversationId}/read")
    class MarkAsRead {

        @Test
        @DisplayName("Đánh dấu đã đọc không truyền messageId → tự động chọn tin mới nhất")
        void markAsRead_noMessageId_marksLatest() throws Exception {
            var now = Instant.now();
            var peer = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(60));
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", now.minusSeconds(60)));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), peer.getId(), "member", now.minusSeconds(60)));
            
            var msg1 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), peer.getId(), null, "text", "hi 1", now.minusSeconds(10)));
            var msg2 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), peer.getId(), null, "text", "hi 2", now));

            mvc.perform(post("/api/conversations/" + conv.getId() + "/read")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            var updatedMember = memberRepo.findById(new ConversationMemberEntity.Key(conv.getId(), aliceId)).orElseThrow();
            org.assertj.core.api.Assertions.assertThat(updatedMember.getLastReadMessageId()).isEqualTo(msg2.getId());
        }

        @Test
        @DisplayName("Đánh dấu đã đọc truyền messageId cụ thể → cập nhật đúng messageId đó")
        void markAsRead_withMessageId_marksSpecific() throws Exception {
            var now = Instant.now();
            var peer = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(60));
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", now.minusSeconds(60)));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), peer.getId(), "member", now.minusSeconds(60)));
            
            var msg1 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), peer.getId(), null, "text", "hi 1", now.minusSeconds(10)));
            var msg2 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), peer.getId(), null, "text", "hi 2", now));

            mvc.perform(post("/api/conversations/" + conv.getId() + "/read?messageId=" + msg1.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            var updatedMember = memberRepo.findById(new ConversationMemberEntity.Key(conv.getId(), aliceId)).orElseThrow();
            org.assertj.core.api.Assertions.assertThat(updatedMember.getLastReadMessageId()).isEqualTo(msg1.getId());
        }

        @Test
        @DisplayName("Đánh dấu đã đọc tin nhắn cũ hơn tin nhắn hiện tại đã đọc → KHÔNG cập nhật")
        void markAsRead_olderMessage_noUpdate() throws Exception {
            var now = Instant.now();
            var peer = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(60));
            conversationRepo.save(conv);
            
            var msg1 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), peer.getId(), null, "text", "hi 1", now.minusSeconds(10)));
            var msg2 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), peer.getId(), null, "text", "hi 2", now));

            // Ban đầu đã đọc tin 2 (mới hơn) — ghi cả last_read_at (DB-01: hai
            // field luôn đi cùng nhau)
            var aliceMember = new ConversationMemberEntity(conv.getId(), aliceId, "member", now.minusSeconds(60));
            aliceMember.setLastReadMessageId(msg2.getId());
            aliceMember.setLastReadAt(msg2.getCreatedAt());
            memberRepo.save(aliceMember);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), peer.getId(), "member", now.minusSeconds(60)));

            // Gửi yêu cầu đọc tin 1 (cũ hơn)
            mvc.perform(post("/api/conversations/" + conv.getId() + "/read?messageId=" + msg1.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            var updatedMember = memberRepo.findById(new ConversationMemberEntity.Key(conv.getId(), aliceId)).orElseThrow();
            // Vẫn phải là tin 2
            org.assertj.core.api.Assertions.assertThat(updatedMember.getLastReadMessageId()).isEqualTo(msg2.getId());
        }

        @Test
        @DisplayName("Đọc tới tin ở giữa → unread count đếm đúng số tin sau mốc đã đọc (DB-01)")
        void markAsRead_middleMessage_unreadCountsRemaining() throws Exception {
            // given — DM Alice↔bob với 3 tin từ bob (t-30, t-20, t-10)
            var now = Instant.now();
            var bob = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, bob.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(60));
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", now.minusSeconds(60)));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), bob.getId(), "member", now.minusSeconds(60)));

            messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), bob.getId(), null, "text", "tin 1", now.minusSeconds(30)));
            var msg2 = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), bob.getId(), null, "text", "tin 2", now.minusSeconds(20)));
            messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conv.getId(), bob.getId(), null, "text", "tin 3", now.minusSeconds(10)));

            // when — Alice đọc tới tin 2 (ở giữa)
            mvc.perform(post("/api/conversations/" + conv.getId() + "/read?messageId=" + msg2.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — chỉ còn tin 3 là chưa đọc → unreadCount = 1
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].peer.username").value("bob"))
                    .andExpect(jsonPath("$.items[0].unreadCount").value(1));
        }

        @Test
        @DisplayName("Chưa đọc vượt 100 tin → unreadCount dừng ở 100 (PERF-04)")
        void unreadCount_moreThanCap_stopsAtHundred() throws Exception {
            // PERF-04: đếm không ngưỡng tốn 396ms trên hội thoại 1 triệu tin, trong khi
            // UI chỉ hiển thị "99+". Cap ở 100 là hành vi có chủ ý, không phải lỗi đếm.

            // given — DM Alice↔carol với 150 tin chưa đọc từ carol
            var now = Instant.now();
            var carol = saveUser("carol", "Carol Lê");
            var dmKey = ChannelNames.dmKey(aliceId, carol.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(600));
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", now.minusSeconds(600)));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), carol.getId(), "member", now.minusSeconds(600)));

            for (int i = 0; i < 150; i++) {
                messageRepo.save(new MessageEntity(
                        "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                        conv.getId(), carol.getId(), null, "text", "tin " + i,
                        now.minusSeconds(500 - i)));
            }

            // when / then — Alice chưa đọc gì, nhưng số trả về dừng ở cap
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].peer.username").value("carol"))
                    .andExpect(jsonPath("$.items[0].unreadCount").value(100));
        }

        @Test
        @DisplayName("Chưa đọc dưới ngưỡng → unreadCount vẫn là số chính xác")
        void unreadCount_belowCap_staysExact() throws Exception {
            // given — 7 tin chưa đọc
            var now = Instant.now();
            var dave = saveUser("dave", "Dave Phạm");
            var dmKey = ChannelNames.dmKey(aliceId, dave.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(300));
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", now.minusSeconds(300)));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), dave.getId(), "member", now.minusSeconds(300)));

            for (int i = 0; i < 7; i++) {
                messageRepo.save(new MessageEntity(
                        "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                        conv.getId(), dave.getId(), null, "text", "tin " + i,
                        now.minusSeconds(200 - i)));
            }

            // when / then
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].peer.username").value("dave"))
                    .andExpect(jsonPath("$.items[0].unreadCount").value(7));
        }

        @Test
        @DisplayName("Nhóm > 50 người → VẪN persist mốc đọc (reset unread) nhưng KHÔNG phát read-receipt")
        void markAsRead_groupLimitExceeded_persistsButSkipsReceipt() throws Exception {
            // given — nhóm 51 thành viên, tin cuối do 1 thành viên khác gửi
            var now = Instant.now();
            var room = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "room", null, "Nhóm lớn", aliceId, now);
            conversationRepo.save(room);

            memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId, "admin", now));
            var sender = saveUser("user0", "User 0");
            memberRepo.save(new ConversationMemberEntity(room.getId(), sender.getId(), "member", now));
            for (int i = 1; i < 50; i++) {
                var p = saveUser("user" + i, "User " + i);
                memberRepo.save(new ConversationMemberEntity(room.getId(), p.getId(), "member", now));
            }

            var msg = messageRepo.save(new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    room.getId(), sender.getId(), null, "text", "hello", now));

            // when — Alice đọc tin
            mvc.perform(post("/api/conversations/" + room.getId() + "/read?messageId=" + msg.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — mốc đọc được persist (không mất khi reload)...
            var updatedMember = memberRepo.findById(
                    new ConversationMemberEntity.Key(room.getId(), aliceId)).orElseThrow();
            org.assertj.core.api.Assertions.assertThat(updatedMember.getLastReadMessageId())
                    .as("nhóm lớn vẫn cập nhật last_read_message_id để unread reset đúng")
                    .isEqualTo(msg.getId());
            // ...nhưng KHÔNG có sự kiện read-receipt nào được đẩy vào outbox
            Integer receiptEvents = jdbc.queryForObject(
                    "SELECT COUNT(*) FROM outbox_events WHERE channel = ?",
                    Integer.class, ChannelNames.room(room.getId()));
            org.assertj.core.api.Assertions.assertThat(receiptEvents)
                    .as("nhóm lớn không phát read-receipt để tránh fan-out")
                    .isZero();
        }

        @Test
        @DisplayName("Không phải thành viên của hội thoại → trả về 403 FORBIDDEN")
        void markAsRead_notMember_returns403() throws Exception {
            var now = Instant.now();
            var peer = saveUser("bob", "Bob Trần");
            var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", dmKey, null, aliceId, now.minusSeconds(60));
            conversationRepo.save(conv);
            
            // Carol không phải thành viên
            var carol = saveUser("carol", "Carol");
            var carolToken = jwt.issue(carol.getId(), "carol");

            mvc.perform(post("/api/conversations/" + conv.getId() + "/read")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }
    }

    @Nested
    @DisplayName("POST /api/conversations/{conversationId}/unread")
    class MarkAsUnread {

        @Test
        @DisplayName("Đánh dấu chưa đọc DM đã đọc → unread quay lại 1 và được persist")
        void markAsUnread_readDm_returnsUnreadOneAndPersists() throws Exception {
            // given — DM có 1 tin từ peer, Alice đã đọc (unread = 0)
            var now = Instant.now();
            var dm = seedDmReturning("bob", "hi Alice", false, now);
            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/read")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // when — Alice đánh dấu chưa đọc
            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/unread")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — tin đến là tin đầu tiên → mốc đọc bị xoá (null), persist trong DB
            var member = memberRepo.findById(
                    new ConversationMemberEntity.Key(dm.conversationId(), aliceId)).orElseThrow();
            org.assertj.core.api.Assertions.assertThat(member.getLastReadAt()).isNull();
            // ...và unread count quay lại đúng 1
            var counts = readUnreadSync();
            org.assertj.core.api.Assertions.assertThat(counts.get(dm.conversationId())).isEqualTo(1);
        }

        @Test
        @DisplayName("Đánh dấu chưa đọc khi chỉ có tin của chính mình → no-op, unread vẫn 0")
        void markAsUnread_onlyOwnMessages_noOp() throws Exception {
            // given — DM mà tin cuối do Alice gửi (không có tin đến nào)
            var now = Instant.now();
            var dm = seedDmReturning("bob", "message from me", true, now);

            // when
            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/unread")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — không có tin đến để đánh dấu chưa đọc → unread vẫn 0
            var counts = readUnreadSync();
            org.assertj.core.api.Assertions.assertThat(counts.get(dm.conversationId())).isEqualTo(0);
        }

        @Test
        @DisplayName("Không phải thành viên của hội thoại → 403 FORBIDDEN")
        void markAsUnread_notMember_returns403() throws Exception {
            var now = Instant.now();
            var dm = seedDmReturning("bob", "hi", false, now);
            var carol = saveUser("carol", "Carol");
            var carolToken = jwt.issue(carol.getId(), "carol");

            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/unread")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }
    }

    /** Gọi GET /api/conversations/unread-sync và parse thành map conversationId → unread count. */
    private Map<?, ?> readUnreadSync() throws Exception {
        var body = mvc.perform(get("/api/conversations/unread-sync")
                        .header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readValue(body, Map.class);
    }

    /** Seed 1 DM Alice ↔ peer với 1 tin nhắn, trả về id conversation + peer để test thao tác. */
    private DmFixture seedDmReturning(String peerUsername, String text, boolean senderIsAlice, Instant when) {
        var peer = saveUser(peerUsername, peerUsername);
        var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                "dm", dmKey, null, aliceId, when.minusSeconds(60));
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", when.minusSeconds(60)));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), peer.getId(), "member", when.minusSeconds(60)));
        var msg = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                conv.getId(), senderIsAlice ? aliceId : peer.getId(), null, "text", text, when);
        messageRepo.save(msg);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(when), msg.getId());
        return new DmFixture(conv.getId(), peer.getId(), peer.getUsername());
    }

    private record DmFixture(String conversationId, String peerId, String peerUsername) {}

    @Nested
    @DisplayName("POST /api/conversations/{conversationId}/clear-history")
    class ClearHistory {

        @Test
        @DisplayName("Xóa lịch sử → set history_cleared_at + tin cũ bị ẩn khỏi danh sách của người gọi")
        void clearHistory_hidesOldMessages_forCaller() throws Exception {
            // given — 1 DM có tin nhắn cũ
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(3600));
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(jsonPath("$.items.length()").value(1));

            // when — Alice xóa lịch sử
            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/clear-history")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — mốc được set và tin cũ biến mất khỏi danh sách
            var member = memberRepo.findById(
                    new ConversationMemberEntity.Key(dm.conversationId(), aliceId)).orElseThrow();
            org.assertj.core.api.Assertions.assertThat(member.getHistoryClearedAt()).isNotNull();

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Tin nhắn mới sau khi xóa vẫn hiển thị (giống Zalo)")
        void clearHistory_keepsMessagesCreatedAfterClear() throws Exception {
            // given — DM có tin cũ, sau đó Alice xóa lịch sử
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(3600));
            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/clear-history")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // when — peer gửi tin mới SAU thời điểm xóa
            var newMsg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    dm.conversationId(), dm.peerId(), null, "text", "tin mới", Instant.now().plusSeconds(3600));
            messageRepo.save(newMsg);
            jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?",
                    java.sql.Timestamp.from(Instant.now().plusSeconds(3600)), newMsg.getId());

            // then — hội thoại xuất hiện lại, chỉ có tin mới
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value("tin mới"));
        }

        @Test
        @DisplayName("Xóa lịch sử phía tôi KHÔNG ảnh hưởng lịch sử của đối phương")
        void clearHistory_doesNotAffectPeer() throws Exception {
            // given
            var dm = seedDmReturning("bob", "tin chung", false, Instant.now().minusSeconds(60));
            var peerToken = jwt.issue(dm.peerId(), dm.peerUsername());

            // when — Alice xóa lịch sử
            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/clear-history")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — peer vẫn thấy đầy đủ tin nhắn
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + peerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value("tin chung"));
        }

        @Test
        @DisplayName("Publish conversation.history_cleared lên kênh system của người gọi (đồng bộ đa thiết bị)")
        void clearHistory_publishesSystemEvent() throws Exception {
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(60));

            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/clear-history")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, Object>> payload = ArgumentCaptor.forClass(Map.class);
            // RT-01: history_cleared qua outbox → publish async, chờ bằng timeout.
            verify(centrifugoClient, timeout(2000)).publish(eq(ChannelNames.system(aliceId)), payload.capture());
            org.assertj.core.api.Assertions.assertThat(payload.getValue())
                    .containsEntry("type", "conversation.history_cleared")
                    .containsEntry("conversationId", dm.conversationId());
        }

        @Test
        @DisplayName("Không phải thành viên của hội thoại → 403 FORBIDDEN")
        void clearHistory_notMember_returns403() throws Exception {
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(60));
            var stranger = saveUser("carol", "Carol");
            var strangerToken = jwt.issue(stranger.getId(), "carol");

            mvc.perform(post("/api/conversations/" + dm.conversationId() + "/clear-history")
                            .header("Authorization", "Bearer " + strangerToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }

        @Test
        @DisplayName("Hội thoại không tồn tại → 404 NOT_FOUND")
        void clearHistory_conversationNotFound_returns404() throws Exception {
            mvc.perform(post("/api/conversations/c_khongtontai/clear-history")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void clearHistory_missingToken_returns401() throws Exception {
            mvc.perform(post("/api/conversations/c_bat_ky/clear-history"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("DELETE /api/conversations/{conversationId}")
    class DeleteConversation {

        @Test
        @DisplayName("Xóa hội thoại → biến mất khỏi danh sách của người gọi")
        void delete_removesConversationFromCallerList() throws Exception {
            // given — 1 DM đang hiển thị trong danh sách
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(3600));
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(jsonPath("$.items.length()").value(1));

            // when — Alice xóa hội thoại
            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // then — danh sách rỗng, mốc lịch sử được đặt
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));

            var member = memberRepo.findById(
                    new ConversationMemberEntity.Key(dm.conversationId(), aliceId)).orElseThrow();
            org.assertj.core.api.Assertions.assertThat(member.getHistoryClearedAt())
                    .as("xóa hội thoại dùng chung mốc history_cleared_at")
                    .isNotNull();
        }

        @Test
        @DisplayName("Người gọi VẪN là thành viên sau khi xóa (không rời nhóm)")
        void delete_keepsMembership() throws Exception {
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(3600));

            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            org.assertj.core.api.Assertions.assertThat(memberRepo.findById(
                            new ConversationMemberEntity.Key(dm.conversationId(), aliceId)))
                    .as("xóa ở phía tôi không được gỡ tư cách thành viên")
                    .isPresent();
        }

        @Test
        @DisplayName("Có tin nhắn mới sau khi xóa → hội thoại quay lại, chỉ chứa tin mới")
        void delete_conversationReappears_whenNewMessageArrives() throws Exception {
            // given — Alice đã xóa hội thoại
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(3600));
            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            // when — peer gửi tin mới
            var newMsg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    dm.conversationId(), dm.peerId(), null, "text", "tin mới", Instant.now().plusSeconds(3600));
            messageRepo.save(newMsg);
            jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?",
                    java.sql.Timestamp.from(Instant.now().plusSeconds(3600)), newMsg.getId());

            // then — hội thoại xuất hiện lại, tin cũ vẫn ẩn
            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value("tin mới"));
        }

        @Test
        @DisplayName("Xóa phía tôi KHÔNG ảnh hưởng danh sách của đối phương")
        void delete_doesNotAffectPeer() throws Exception {
            var dm = seedDmReturning("bob", "tin chung", false, Instant.now().minusSeconds(60));
            var peerToken = jwt.issue(dm.peerId(), dm.peerUsername());

            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/conversations").header("Authorization", "Bearer " + peerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].lastMessage.text").value("tin chung"));
        }

        @Test
        @DisplayName("Publish conversation.deleted lên kênh system của người gọi (đồng bộ đa thiết bị)")
        void delete_publishesSystemEvent() throws Exception {
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(60));

            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, Object>> payload = ArgumentCaptor.forClass(Map.class);
            // RT-01: đi qua outbox → publish async, chờ bằng timeout.
            verify(centrifugoClient, timeout(2000)).publish(eq(ChannelNames.system(aliceId)), payload.capture());
            org.assertj.core.api.Assertions.assertThat(payload.getValue())
                    .as("thiết bị khác cần phân biệt được xóa hội thoại với xóa lịch sử")
                    .containsEntry("type", "conversation.deleted")
                    .containsEntry("conversationId", dm.conversationId());
        }

        @Test
        @DisplayName("Gọi lại lần hai → vẫn 200 (idempotent)")
        void delete_calledTwice_isIdempotent() throws Exception {
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(60));

            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Không phải thành viên của hội thoại → 403 FORBIDDEN")
        void delete_notMember_returns403() throws Exception {
            var dm = seedDmReturning("bob", "tin cũ", false, Instant.now().minusSeconds(60));
            var stranger = saveUser("carol", "Carol");
            var strangerToken = jwt.issue(stranger.getId(), "carol");

            mvc.perform(delete("/api/conversations/" + dm.conversationId())
                            .header("Authorization", "Bearer " + strangerToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }

        @Test
        @DisplayName("Hội thoại không tồn tại → 404 NOT_FOUND")
        void delete_conversationNotFound_returns404() throws Exception {
            mvc.perform(delete("/api/conversations/c_khongtontai")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void delete_missingToken_returns401() throws Exception {
            mvc.perform(delete("/api/conversations/c_bat_ky"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("GET /api/conversations/unread-sync")
    class UnreadSync {

        @Test
        @DisplayName("Trả về map các cuộc hội thoại kèm unread count chính xác")
        void getUnreadSync_returnsCorrectCounts() throws Exception {
            var now = Instant.now();
            seedDmWithMessage("bob", "Bob Trần", "msg from bob", false, now.minusSeconds(10));
            seedDmWithMessage("carol", "Carol Lê", "msg from carol", false, now);

            mvc.perform(get("/api/conversations/unread-sync").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.*").exists());
        }
    }
}
