package com.example.chat.chat.bookmark;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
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
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * IT cho bookmark (US5 — "Tin nhắn quan trọng" theo Zalo).
 *
 * Cover FR-029..FR-034:
 *  - Set / unset bookmark
 *  - Idempotent: PUT true 2 lần → 1 row, cùng bookmarkedAt
 *  - Bookmark ngoài DM caller → 404
 *  - Limit 1000 → 409 BOOKMARK_LIMIT_REACHED
 *  - List bookmark sort theo bookmarkedAt DESC + pagination cursor
 *  - Tin recall → entry GIỮ với placeholder text=null + isRecalled=true
 *  - Bob không thấy bookmark của Alice
 *  - Tin trước mốc "xoá lịch sử" của chính mình không hiện, không chiếm hạn mức
 *  - Auth: thiếu token → 401
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class BookmarkControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageBookmarkRepository bookmarkRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private com.example.chat.chat.room.settings.RoomSettingsRepository settingsRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private String bobToken;
    private ConversationEntity dm;

    @BeforeEach
    void setUp() {
        bookmarkRepo.deleteAll();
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

    private ConversationEntity saveRoomConversation(String creatorId, String name, String... memberIds) {
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                "room", null, name, creatorId, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), creatorId, "admin", Instant.now()));
        for (var mId : memberIds) {
            memberRepo.save(new ConversationMemberEntity(conv.getId(), mId, "member", Instant.now()));
        }
        return conv;
    }

    private MessageEntity seedMessage(ConversationEntity conv, String senderId, String text) {
        var m = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conv.getId(), senderId, null, "text", text, Instant.now());
        return messageRepo.saveAndFlush(m);
    }

    /**
     * Tin với {@code created_at} cụ thể. Phải đi qua {@code jdbcSave}: đường JPA
     * để database tự sinh {@code created_at} nên mốc truyền vào bị bỏ qua.
     */
    private MessageEntity seedMessageAt(ConversationEntity conv, String senderId, String text, Instant createdAt) {
        var m = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conv.getId(), senderId, null, "text", text, createdAt);
        return messageRepo.jdbcSave(m);
    }

    /** Giống "xoá lịch sử trò chuyện" phía [userId]: chỉ dời mốc của chính người đó. */
    private void clearHistory(ConversationEntity conv, String userId, Instant clearedAt) {
        var member = memberRepo.findById(new ConversationMemberEntity.Key(conv.getId(), userId)).orElseThrow();
        member.setHistoryClearedAt(clearedAt);
        memberRepo.saveAndFlush(member);
    }

    @Nested
    @DisplayName("PUT /api/chat/messages/{id}/bookmark — Set/Unset")
    class SetUnset {

        @Test
        @DisplayName("SEC-21: Nhóm ẩn lịch sử với thành viên mới — bookmark tin trước khi mình vào nhóm → 404, không lưu gì")
        void bookmark_messageBeforeJoinCutoff_returns404() throws Exception {
            // given — alice tạo nhóm, tin cũ gửi 1 giờ trước; bob vừa vào, nhóm tắt xem lịch sử
            var room = saveRoomConversation(aliceId, "Nhóm kín", bobId);
            var settings = new com.example.chat.chat.room.settings.RoomSettingsEntity(room.getId());
            settings.setAllowNewMemberReadHistory(false);
            settingsRepo.save(settings);
            var oldMessage = seedMessageAt(room, aliceId, "bí mật trước khi Bob vào",
                    Instant.now().minus(1, java.time.temporal.ChronoUnit.HOURS));

            // when / then
            mvc.perform(put("/api/chat/messages/" + oldMessage.getId() + "/bookmark")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isNotFound());

            assertThat(bookmarkRepo.countByIdUserId(bobId)).isZero();
        }


        @Test
        @DisplayName("Bookmark = true → 200 + INSERT row + bookmarkedAt > 0")
        // FR-029
        void setBookmark_true() throws Exception {
            var msg = seedMessage(dm, bobId, "địa chỉ shop X");

            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/bookmark")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messageId").value(msg.getId()))
                    .andExpect(jsonPath("$.bookmarked").value(true))
                    .andExpect(jsonPath("$.bookmarkedAt").isNumber());

            assertThat(bookmarkRepo.count()).isEqualTo(1);
            assertThat(bookmarkRepo.existsByIdUserIdAndIdMessageId(aliceId, msg.getId()))
                    .isTrue();
        }

        @Test
        @DisplayName("Bookmark = false (sau khi đã bookmark) → DELETE row")
        void unsetBookmark() throws Exception {
            var msg = seedMessage(dm, bobId, "x");
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), Instant.now()));

            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/bookmark")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.bookmarked").value(false))
                    .andExpect(jsonPath("$.bookmarkedAt").doesNotExist());

            assertThat(bookmarkRepo.count()).isZero();
        }

        @Test
        @DisplayName("Bookmark idempotent: PUT true 2 lần → 1 row, giữ bookmarkedAt ban đầu")
        void idempotentSet() throws Exception {
            var msg = seedMessage(dm, bobId, "x");

            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/bookmark")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isOk());
            long firstTs = bookmarkRepo.findAll().get(0).getBookmarkedAt().toEpochMilli();

            // Đợi 5ms để chứng minh không insert mới
            Thread.sleep(5);

            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/bookmark")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.bookmarkedAt").value(firstTs));

            assertThat(bookmarkRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Bookmark tin ngoài DM caller → 404")
        // FR-029 implicit (chỉ member mới được bookmark)
        void bookmarkOutsideDm() throws Exception {
            var carol = saveUser("carol", "Carol");
            var carolToken = jwt.issue(carol.getId(), "carol");
            var msg = seedMessage(dm, aliceId, "tin trong DM Alice-Bob");

            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/bookmark")
                            .header("Authorization", "Bearer " + carolToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));

            assertThat(bookmarkRepo.count()).isZero();
        }

        @Test
        @DisplayName("Vượt limit 1000 → 409 BOOKMARK_LIMIT_REACHED")
        // FR-032
        void limitReached() throws Exception {
            // Seed 1000 bookmark fake (dùng msg id giả để insert thẳng) — nhưng
            // FK constraint từ V7 yêu cầu message_id phải tồn tại. Tạo 1001 message
            // và bookmark 1000 trong số đó.
            var ids = new java.util.ArrayList<String>(1001);
            for (int i = 0; i < 1001; i++) {
                ids.add(seedMessage(dm, aliceId, "m" + i).getId());
            }
            var rows = new java.util.ArrayList<MessageBookmarkEntity>(1000);
            for (int i = 0; i < 1000; i++) {
                rows.add(new MessageBookmarkEntity(aliceId, ids.get(i), Instant.now()));
            }
            bookmarkRepo.saveAll(rows);
            assertThat(bookmarkRepo.countByIdUserId(aliceId)).isEqualTo(1000);

            // PUT thứ 1001 → 409
            mvc.perform(put("/api/chat/messages/" + ids.get(1000) + "/bookmark")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("BOOKMARK_LIMIT_REACHED"));
        }

        @Test
        @DisplayName("Thiếu token → 401")
        void missingToken() throws Exception {
            var msg = seedMessage(dm, aliceId, "x");
            mvc.perform(put("/api/chat/messages/" + msg.getId() + "/bookmark")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"bookmarked\":true}"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("GET /api/me/bookmarks — List")
    class List {

        @Test
        @DisplayName("Empty → items rỗng, hasMore=false")
        void emptyList() throws Exception {
            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0))
                    .andExpect(jsonPath("$.hasMore").value(false));
        }

        @Test
        @DisplayName("5 bookmark từ 2 DM khác nhau → 5 entry sort theo bookmarkedAt DESC, có originDm.peer")
        void listSortedDesc() throws Exception {
            var carol = saveUser("carol", "Carol");
            var dmAliceCarol = saveDmConversation(aliceId, carol.getId());

            var m1 = seedMessage(dm, bobId, "from-bob-1");
            var m2 = seedMessage(dm, bobId, "from-bob-2");
            var m3 = seedMessage(dm, bobId, "from-bob-3");
            var m4 = seedMessage(dmAliceCarol, carol.getId(), "from-carol-1");
            var m5 = seedMessage(dmAliceCarol, carol.getId(), "from-carol-2");

            // Seed bookmark theo thứ tự ts asc → list trả desc.
            Instant base = Instant.now();
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, m1.getId(), base));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, m2.getId(), base.plusMillis(10)));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, m3.getId(), base.plusMillis(20)));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, m4.getId(), base.plusMillis(30)));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, m5.getId(), base.plusMillis(40)));

            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(5))
                    .andExpect(jsonPath("$.items[0].message.text").value("from-carol-2"))
                    .andExpect(jsonPath("$.items[0].originDm.peer.username").value("carol"))
                    .andExpect(jsonPath("$.items[2].message.text").value("from-bob-3"))
                    .andExpect(jsonPath("$.items[2].originDm.peer.username").value("bob"))
                    .andExpect(jsonPath("$.items[4].message.text").value("from-bob-1"));
        }

        @Test
        @DisplayName("Bookmark tin đã recall → entry GIỮ với message.text=null + isRecalled=true (FR-013b, FR-033)")
        void recalledMessagePlaceholder() throws Exception {
            var msg = seedMessage(dm, bobId, "before recall");
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), Instant.now()));

            // Simulate recall: wipe text + set recalledAt
            msg.setRecalledAt(Instant.now());
            msg.setText(null);
            messageRepo.save(msg);

            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.isRecalled").value(true))
                    .andExpect(jsonPath("$.items[0].message.text").doesNotExist());
        }

        @Test
        @DisplayName("Pagination: limit=2 + before cursor → trả đúng 2 entry kế tiếp")
        void pagination() throws Exception {
            var msgs = new java.util.ArrayList<MessageEntity>(5);
            for (int i = 0; i < 5; i++) {
                msgs.add(seedMessage(dm, bobId, "msg-" + i));
            }
            Instant base = Instant.now();
            for (int i = 0; i < 5; i++) {
                bookmarkRepo.save(new MessageBookmarkEntity(
                        aliceId, msgs.get(i).getId(), base.plusMillis(i * 10L)));
            }

            // Trang 1: limit=2 → 2 entry mới nhất (msg-4, msg-3)
            var first = mvc.perform(get("/api/me/bookmarks")
                            .param("limit", "2")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].message.text").value("msg-4"))
                    .andExpect(jsonPath("$.items[1].message.text").value("msg-3"))
                    .andExpect(jsonPath("$.hasMore").value(true))
                    .andReturn();
            long nextBefore = json.readTree(first.getResponse().getContentAsString())
                    .get("nextBefore").asLong();

            // Trang 2: dùng cursor → 2 entry kế tiếp (msg-2, msg-1)
            mvc.perform(get("/api/me/bookmarks")
                            .param("limit", "2")
                            .param("before", String.valueOf(nextBefore))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].message.text").value("msg-2"))
                    .andExpect(jsonPath("$.items[1].message.text").value("msg-1"));
        }

        @Test
        @DisplayName("Room bookmark → trả về originDm.peer chứa thông tin nhóm chat")
        void roomBookmarkInfo() throws Exception {
            var room = saveRoomConversation(aliceId, "Nhóm Gia Đình", bobId);
            var msg = seedMessage(room, bobId, "tin nhắn nhóm");
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), Instant.now()));

            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.text").value("tin nhắn nhóm"))
                    .andExpect(jsonPath("$.items[0].originDm.conversationId").value(room.getId()))
                    .andExpect(jsonPath("$.items[0].originDm.peer.id").value(room.getId()))
                    .andExpect(jsonPath("$.items[0].originDm.peer.displayName").value("Nhóm Gia Đình"));
        }

        @Test
        @DisplayName("Bookmark trỏ tin không còn tồn tại → bỏ khỏi kết quả VÀ xoá row rác")
        void orphanBookmarkIsSelfHealed() throws Exception {
            // given — 1 bookmark còn tin, 1 bookmark trỏ tin đã bị xoá cứng
            var alive = seedMessage(dm, bobId, "còn sống");
            var purged = seedMessage(dm, bobId, "sẽ bị purge");
            Instant base = Instant.now();
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, alive.getId(), base));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, purged.getId(), base.plusMillis(10)));
            messageRepo.jdbcDelete(purged.getId(), purged.getCreatedAt());

            // when / then — chỉ còn entry hợp lệ
            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.text").value("còn sống"));

            // và row rác đã bị dọn để không ăn hạn mức 1000
            assertThat(bookmarkRepo.existsByIdUserIdAndIdMessageId(aliceId, purged.getId()))
                    .as("bookmark mồ côi phải bị xoá sau lượt list")
                    .isFalse();
            assertThat(bookmarkRepo.countByIdUserId(aliceId)).isEqualTo(1);
        }

        @Test
        @DisplayName("Bob không thấy bookmark của Alice (private theo FR-030)")
        void bookmarkIsPrivate() throws Exception {
            var msg = seedMessage(dm, aliceId, "x");
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), Instant.now()));

            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Thiếu token → 401")
        void missingToken() throws Exception {
            mvc.perform(get("/api/me/bookmarks"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Tin trước mốc xoá lịch sử")
    class HistoryCleared {

        @Test
        @DisplayName("Alice xoá lịch sử → bookmark tin trước mốc biến khỏi danh sách, tin sau mốc vẫn còn")
        void list_excludesMessagesBeforeOwnHistoryClear() throws Exception {
            // given — tin cũ đánh dấu trước khi xoá lịch sử, tin mới gửi sau đó
            Instant now = Instant.now();
            var beforeClear = seedMessageAt(dm, bobId, "tin trước mốc", now.minusSeconds(120));
            var afterClear = seedMessageAt(dm, bobId, "tin sau mốc", now);
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, beforeClear.getId(), now.minusSeconds(90)));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, afterClear.getId(), now));
            clearHistory(dm, aliceId, now.minusSeconds(60));

            // when / then — tin trước mốc không mở được nên không liệt kê
            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.text").value("tin sau mốc"));

            // row vẫn giữ nguyên, chỉ không hiển thị
            assertThat(bookmarkRepo.existsByIdUserIdAndIdMessageId(aliceId, beforeClear.getId()))
                    .as("lọc lúc đọc, không xoá dữ liệu")
                    .isTrue();
        }

        @Test
        @DisplayName("Bob xoá lịch sử phía Bob → bookmark của Alice trong cùng DM vẫn hiện")
        void list_ignoresOtherMembersHistoryClear() throws Exception {
            // given
            Instant now = Instant.now();
            var msg = seedMessageAt(dm, bobId, "tin chung", now.minusSeconds(120));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), now.minusSeconds(90)));
            clearHistory(dm, bobId, now.minusSeconds(60));

            // when / then — mốc là của riêng từng người
            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.text").value("tin chung"));
        }

        @Test
        @DisplayName("Bookmark của tin trước mốc không chiếm hạn mức 1000")
        void quota_excludesMessagesBeforeOwnHistoryClear() {
            // FR-032 — hạn mức đếm theo bookmark đang hiện
            // given
            Instant now = Instant.now();
            var beforeClear = seedMessageAt(dm, bobId, "tin trước mốc", now.minusSeconds(120));
            var afterClear = seedMessageAt(dm, bobId, "tin sau mốc", now);
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, beforeClear.getId(), now.minusSeconds(90)));
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, afterClear.getId(), now));
            clearHistory(dm, aliceId, now.minusSeconds(60));

            // when / then
            assertThat(bookmarkRepo.countVisibleForUser(aliceId)).isEqualTo(1);
            assertThat(bookmarkRepo.countByIdUserId(aliceId)).isEqualTo(2);
        }
    }
}

