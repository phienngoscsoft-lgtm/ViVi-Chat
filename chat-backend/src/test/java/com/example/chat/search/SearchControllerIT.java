package com.example.chat.search;

import com.example.chat.auth.AppJwtService;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class SearchControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private com.example.chat.chat.conversation.UserNicknameRepository nicknameRepo;
    @Autowired private org.springframework.jdbc.core.JdbcTemplate jdbc;

    private String aliceId;
    private String aliceToken;

    @BeforeEach
    void seed() {
        // FK order: messages → members → conversations → users
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
        nicknameRepo.deleteAll();

        var alice = saveUser("alice", "Alice Nguyễn");
        aliceId = alice.getId();
        aliceToken = jwt.issue(aliceId, "alice");
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforsearchtests0000000000000000000000000000",
                displayName, Instant.now()));
    }

    /** Tạo cuộc DM Alice ↔ peer; trả về peer entity để các test seed thêm message. */
    private UserEntity seedDm(String peerUsername, String peerDisplay) {
        var peer = saveUser(peerUsername, peerDisplay);
        var dmKey = ChannelNames.dmKey(aliceId, peer.getId());
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                "dm", dmKey, null, aliceId, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), peer.getId(), "member", Instant.now()));
        return peer;
    }

    private String conversationIdOf(String peerId) {
        return conversationRepo.findByDmKey(ChannelNames.dmKey(aliceId, peerId))
                .orElseThrow()
                .getId();
    }

    private MessageEntity saveMessage(String conversationId, String senderId, String text, Instant when) {
        var msg = messageRepo.save(new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                conversationId, senderId, null, "text", text, when));
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(when), msg.getId());
        return msg;
    }

    @Nested
    @DisplayName("GET /api/search — Tên gợi nhớ (kiểu Zalo)")
    class Nickname {

        @Test
        @DisplayName("Mục Liên hệ hiện TÊN GỢI NHỚ, và gõ tên gợi nhớ thì tìm ra người đó")
        void contactHitShowsAndMatchesNickname() throws Exception {
            // given — Alice gọi Bob là "Thưởng"; tên hiển thị của Bob khác hẳn
            var bob = seedDm("bob", "Bob Trần");
            nicknameRepo.save(new com.example.chat.chat.conversation.UserNicknameEntity(
                    aliceId, bob.getId(), "Thưởng"));

            // when / then — gõ đúng tên gợi nhớ, và kết quả cũng phải mang tên đó
            mvc.perform(get("/api/search")
                            .param("q", "Thưởng")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contacts.length()").value(1))
                    .andExpect(jsonPath("$.contacts[0].username").value("bob"))
                    .andExpect(jsonPath("$.contacts[0].displayName").value("Thưởng"));
        }

        @Test
        @DisplayName("Kết quả tìm tin nhắn hiện TÊN GỢI NHỚ của người xem, không phải tên hiển thị toàn cục")
        void messageHitShowsNickname() throws Exception {
            // given — Alice gọi Bob là "Sếp"; Bob nhắn cho Alice một tin
            var bob = seedDm("bob", "Bob Trần");
            nicknameRepo.save(new com.example.chat.chat.conversation.UserNicknameEntity(
                    aliceId, bob.getId(), "Sếp"));
            saveMessage(conversationIdOf(bob.getId()), bob.getId(),
                    "gửi lại báo giá nhé", Instant.now());

            // when / then — nếu chỗ này trả tên toàn cục thì cùng một người sẽ
            // mang hai tên: "Sếp" ở danh sách hội thoại, "Bob Trần" ở kết quả tìm.
            mvc.perform(get("/api/search")
                            .param("q", "báo giá")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages[0].peer.displayName").value("Sếp"))
                    .andExpect(jsonPath("$.messages[0].senderDisplayName").value("Sếp"));
        }
    }

    @Nested
    @DisplayName("GET /api/search?scope=all — Happy")
    class ScopeAll {

        @Test
        @DisplayName("Khớp cả contacts (prefix username) và messages (substring text) → trả cả 2 nhóm")
        void mixedHits() throws Exception {
            var bob = seedDm("bobdang", "Bob Đăng");
            saveMessage(conversationIdOf(bob.getId()), aliceId, "hi bob đang ở đâu", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "bob")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.query").value("bob"))
                    .andExpect(jsonPath("$.contacts.length()").value(1))
                    .andExpect(jsonPath("$.contacts[0].username").value("bobdang"))
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].snippet").value("hi bob đang ở đâu"));
        }

        @Test
        @DisplayName("Mặc định scope=all khi không truyền tham số")
        void defaultsToAll() throws Exception {
            seedDm("bob", "Bob Trần");

            mvc.perform(get("/api/search")
                            .param("q", "bob")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contacts.length()").value(1))
                    .andExpect(jsonPath("$.messages").isArray());
        }

        @Test
        @DisplayName("Tab Tất cả cap mỗi nhóm 5 hit (PREVIEW_LIMIT)")
        void capsPreviewLimit() throws Exception {
            var bob = seedDm("bob", "Bob Trần");
            String convId = conversationIdOf(bob.getId());
            for (int i = 0; i < 7; i++) {
                saveMessage(convId, aliceId, "keyword msg #" + i,
                        Instant.now().minusSeconds(60L * i));
            }

            mvc.perform(get("/api/search")
                            .param("q", "keyword")
                            .param("scope", "all")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(SearchService.PREVIEW_LIMIT));
        }

        @Test
        @DisplayName("Khớp tên nhóm chat → trả về nhóm trong groups")
        void groupHits() throws Exception {
            var conv = new ConversationEntity(
                    "c_room1",
                    "room", null, "Nhóm Dự Án Web", aliceId, Instant.now());
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "admin", Instant.now()));

            mvc.perform(get("/api/search")
                            .param("q", "Dự Án")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.groups.length()").value(1))
                    .andExpect(jsonPath("$.groups[0].name").value("Nhóm Dự Án Web"))
                    .andExpect(jsonPath("$.groups[0].memberCount").value(1));
        }
    }

    @Nested
    @DisplayName("GET /api/search — Tìm bỏ dấu (accent-insensitive)")
    class AccentInsensitive {

        @Test
        @DisplayName("Gõ không dấu 'du an' → khớp tên nhóm có dấu 'Nhóm Dự Án Web'")
        void groupNameMatchesWithoutAccents() throws Exception {
            var conv = new ConversationEntity(
                    "c_room_accent", "room", null, "Nhóm Dự Án Web", aliceId, Instant.now());
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "admin", Instant.now()));

            mvc.perform(get("/api/search")
                            .param("q", "du an")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.groups.length()").value(1))
                    .andExpect(jsonPath("$.groups[0].name").value("Nhóm Dự Án Web"));
        }

        @Test
        @DisplayName("Gõ không dấu 'hop chieu nay' → khớp nội dung tin nhắn có dấu")
        void messageTextMatchesWithoutAccents() throws Exception {
            var bob = seedDm("bob", "Bob Trần");
            var convId = conversationIdOf(bob.getId());
            saveMessage(convId, bob.getId(), "Họp chiều nay lúc 3 giờ nhé", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "hop chieu nay")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].snippet")
                            .value("Họp chiều nay lúc 3 giờ nhé"));
        }

        @Test
        @DisplayName("Gõ 'd' → liên hệ gợi ý cả tên bắt đầu bằng 'D' lẫn 'Đ'")
        void contactSuggestsBothDAndDStroke() throws Exception {
            saveUser("ducnm", "Đức Nguyễn");
            saveUser("dungtv", "Dũng Trần");

            mvc.perform(get("/api/search")
                            .param("q", "d")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contacts[*].username",
                            org.hamcrest.Matchers.containsInAnyOrder("ducnm", "dungtv")));
        }
    }

    @Nested
    @DisplayName("GET /api/search?scope=messages")
    class ScopeMessages {

        @Test
        @DisplayName("Chỉ trả messages, contacts rỗng kể cả khi có user khớp")
        void messagesOnly() throws Exception {
            var bob = seedDm("bobkeyword", "Bob");
            saveMessage(conversationIdOf(bob.getId()), aliceId, "this has keyword", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "keyword")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contacts.length()").value(0))
                    .andExpect(jsonPath("$.messages.length()").value(1));
        }

        @Test
        @DisplayName("Tin đã recall KHÔNG xuất hiện trong kết quả (recalled_at IS NOT NULL)")
        void excludesRecalled() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            var recalled = saveMessage(convId, aliceId, "secret recalled text", Instant.now());
            recalled.setRecalledAt(Instant.now());
            messageRepo.save(recalled);

            mvc.perform(get("/api/search")
                            .param("q", "secret")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(0));
        }

        @Test
        @DisplayName("Tab chuyên biệt cap 50 hit (FULL_LIMIT)")
        void capsFullLimit() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            for (int i = 0; i < 55; i++) {
                saveMessage(convId, aliceId, "kw msg #" + i, Instant.now().minusSeconds(60L * i));
            }

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(SearchService.FULL_LIMIT));
        }

        @Test
        @DisplayName("Hit gần nhất đứng đầu (order by created_at desc)")
        void newestFirst() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, aliceId, "kw old", Instant.now().minusSeconds(3600));
            saveMessage(convId, aliceId, "kw mid", Instant.now().minusSeconds(1800));
            saveMessage(convId, aliceId, "kw new", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages[0].snippet").value("kw new"))
                    .andExpect(jsonPath("$.messages[1].snippet").value("kw mid"))
                    .andExpect(jsonPath("$.messages[2].snippet").value("kw old"));
        }

        @Test
        @DisplayName("senderIsMe = true khi viewer là sender, false khi peer gửi")
        void senderIsMeFlag() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, aliceId, "kw from me", Instant.now());
            saveMessage(convId, bob.getId(), "kw from peer", Instant.now().minusSeconds(60));

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages[0].senderIsMe").value(true))
                    .andExpect(jsonPath("$.messages[1].senderIsMe").value(false));
        }

        @Test
        @DisplayName("Không xuất hiện tin của hội thoại mà viewer không phải member")
        void excludesNonMember() throws Exception {
            var bob = saveUser("bob", "Bob");
            var carol = saveUser("carol", "Carol");
            // DM bob↔carol — alice không phải member
            var conv = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    "dm", ChannelNames.dmKey(bob.getId(), carol.getId()), null, bob.getId(), Instant.now());
            conversationRepo.save(conv);
            memberRepo.save(new ConversationMemberEntity(conv.getId(), bob.getId(), "member", Instant.now()));
            memberRepo.save(new ConversationMemberEntity(conv.getId(), carol.getId(), "member", Instant.now()));
            saveMessage(conv.getId(), bob.getId(), "private keyword talk", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "keyword")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(0));
        }
    }

    @Nested
    @DisplayName("GET /api/search?scope=contacts")
    class ScopeContacts {

        @Test
        @DisplayName("Chỉ trả contacts, messages rỗng kể cả khi có tin khớp")
        void contactsOnly() throws Exception {
            var bob = seedDm("keywordbob", "Bob");
            saveMessage(conversationIdOf(bob.getId()), aliceId, "has keyword inside", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "keyword")
                            .param("scope", "contacts")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contacts.length()").value(1))
                    .andExpect(jsonPath("$.messages.length()").value(0));
        }
    }

    @Nested
    @DisplayName("Avatar trong kết quả tìm kiếm")
    class AvatarInResults {

        @Test
        @DisplayName("Peer đã có avatar → messages[].peer.avatar trả đủ 4 size URL")
        void messageHitCarriesPeerAvatar() throws Exception {
            // given — peer có avatar đã upload
            var bob = seedDm("bobavatar", "Bob Ảnh");
            bob.setAvatarBaseKey("base-key-bob");
            bob.setAvatarMime("image/jpeg");
            userJpa.save(bob);
            saveMessage(conversationIdOf(bob.getId()), aliceId, "chào bob nhé", Instant.now());

            // when / then — client render được ảnh thật thay vì chữ cái đầu
            mvc.perform(get("/api/search")
                            .param("q", "chào")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages[0].peer.avatar.mediumUrl")
                            .value("http://localhost:9000/avatars-test/user/base-key-bob/128.jpg"))
                    .andExpect(jsonPath("$.messages[0].peer.avatar.xlargeUrl")
                            .value("http://localhost:9000/avatars-test/user/base-key-bob/512.jpg"));
        }

        @Test
        @DisplayName("Peer chưa đặt avatar → messages[].peer.avatar = null (client tự render chữ cái)")
        void messageHitWithoutAvatarStaysNull() throws Exception {
            var bob = seedDm("bobplain", "Bob Trơn");
            saveMessage(conversationIdOf(bob.getId()), aliceId, "chào bob nhé", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "chào")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages[0].peer.avatar").doesNotExist())
                    .andExpect(jsonPath("$.messages[0].peer.displayName").value("Bob Trơn"));
        }
    }

    @Nested
    @DisplayName("Wildcard literal (escape)")
    class WildcardLiteral {

        @Test
        @DisplayName("Query '%' không bypass filter — chỉ khớp record chứa literal '%'")
        void percentLiteral() throws Exception {
            var bob = seedDm("bob", "Bob");
            saveMessage(conversationIdOf(bob.getId()), aliceId, "100% off sale", Instant.now());
            saveMessage(conversationIdOf(bob.getId()), aliceId, "no percent here", Instant.now());

            mvc.perform(get("/api/search")
                            .param("q", "%")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].snippet").value("100% off sale"));
        }
    }

    @Nested
    @DisplayName("Filter senderId + khoảng ngày (scope=messages)")
    class Filters {

        @Test
        @DisplayName("senderId = viewer → chỉ trả tin do viewer gửi")
        void filterBySenderViewer() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, aliceId, "alice kw 1", Instant.now());
            saveMessage(convId, bob.getId(), "bob kw 1", Instant.now().minusSeconds(60));

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .param("senderId", aliceId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].senderId").value(aliceId));
        }

        @Test
        @DisplayName("senderId = peer → chỉ trả tin do peer gửi")
        void filterBySenderPeer() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, aliceId, "alice kw", Instant.now());
            saveMessage(convId, bob.getId(), "bob kw", Instant.now().minusSeconds(60));

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .param("senderId", bob.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].senderId").value(bob.getId()));
        }

        @Test
        @DisplayName("Khoảng [from, to) lọc đúng — chỉ tin trong khoảng được trả")
        void filterByDateRange() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            Instant now = Instant.now();
            // Tin "kw old" cách 10 ngày → ngoài khoảng [7 ngày trước, hiện tại)
            saveMessage(convId, aliceId, "kw old", now.minusSeconds(10L * 24 * 3600));
            // Tin "kw recent" cách 3 ngày → trong khoảng
            saveMessage(convId, aliceId, "kw recent", now.minusSeconds(3L * 24 * 3600));
            // Tin "kw now" sát hiện tại → trong khoảng
            saveMessage(convId, aliceId, "kw now", now.minusSeconds(60));

            long fromMs = now.minusSeconds(7L * 24 * 3600).toEpochMilli();
            long toMs = now.plusSeconds(1).toEpochMilli();

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .param("from", String.valueOf(fromMs))
                            .param("to", String.valueOf(toMs))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(2));
        }

        @Test
        @DisplayName("from >= to → 400 VALIDATION_FAILED")
        void invalidDateRange() throws Exception {
            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .param("from", "2000000")
                            .param("to", "1000000")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Kết hợp senderId + range → giao của 2 filter")
        void filterCombined() throws Exception {
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            Instant now = Instant.now();
            saveMessage(convId, aliceId, "kw alice old", now.minusSeconds(10L * 24 * 3600));
            saveMessage(convId, aliceId, "kw alice recent", now.minusSeconds(60));
            saveMessage(convId, bob.getId(), "kw bob recent", now.minusSeconds(30));

            long fromMs = now.minusSeconds(7L * 24 * 3600).toEpochMilli();
            long toMs = now.plusSeconds(1).toEpochMilli();

            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "messages")
                            .param("senderId", aliceId)
                            .param("from", String.valueOf(fromMs))
                            .param("to", String.valueOf(toMs))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].snippet").value("kw alice recent"));
        }
    }

    @Nested
    @DisplayName("Validation 400")
    class Validation {

        @Test
        @DisplayName("Thiếu tham số 'q' → 400 VALIDATION_FAILED")
        void missingQ() throws Exception {
            mvc.perform(get("/api/search").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Query rỗng → 400 VALIDATION_FAILED")
        void emptyQ() throws Exception {
            mvc.perform(get("/api/search")
                            .param("q", "")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("Query > 64 ký tự → 400 VALIDATION_FAILED")
        void tooLong() throws Exception {
            mvc.perform(get("/api/search")
                            .param("q", "a".repeat(65))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("scope không hợp lệ → fallback 'all' (không lỗi)")
        void unknownScopeFallsBack() throws Exception {
            mvc.perform(get("/api/search")
                            .param("q", "alice")
                            .param("scope", "blahbleh")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("GET /api/search — Không lộ phần lịch sử người xem đã xoá")
    class ClearedHistory {

        // Trục thời gian: tin cũ → mốc Alice xoá lịch sử DM → tin mới.
        private final Instant beforeClear = Instant.now().minusSeconds(120);
        private final Instant clearedAt = Instant.now().minusSeconds(60);
        private final Instant afterClear = Instant.now().minusSeconds(30);

        @Test
        // Rà soát DB 2026-09-26: tìm kiếm toàn cục từng bỏ qua history_cleared_at
        @DisplayName("Đã xoá lịch sử DM → tab Tin nhắn chỉ ra tin gửi SAU mốc xoá")
        void messages_afterClearingDmHistory_returnsOnlyMessagesAfterClear() throws Exception {
            // given
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, bob.getId(), "mật khẩu wifi cũ", beforeClear);
            clearHistoryOf(convId, aliceId, clearedAt);
            saveMessage(convId, bob.getId(), "mật khẩu wifi mới", afterClear);

            // when / then
            mvc.perform(get("/api/search")
                            .param("q", "mật khẩu wifi")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].snippet").value("mật khẩu wifi mới"));
        }

        @Test
        @DisplayName("Đã xoá lịch sử DM → tab Tệp không ra tệp gửi TRƯỚC mốc xoá")
        void files_afterClearingDmHistory_hidesOlderFiles() throws Exception {
            // given
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveFileMessage(convId, bob.getId(), "bang-luong-thang-8.xlsx", beforeClear);
            clearHistoryOf(convId, aliceId, clearedAt);

            // when / then
            mvc.perform(get("/api/search")
                            .param("q", "bang-luong")
                            .param("scope", "files")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(0));
        }

        @Test
        @DisplayName("Xoá lịch sử chỉ ở phía người xoá → đối phương vẫn tìm ra tin cũ")
        void messages_byPeerOfUserWhoCleared_stillFindsOldMessages() throws Exception {
            // given
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, bob.getId(), "mật khẩu wifi cũ", beforeClear);
            clearHistoryOf(convId, aliceId, clearedAt);

            // when / then
            mvc.perform(get("/api/search")
                            .param("q", "mật khẩu wifi")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + jwt.issue(bob.getId(), "bob")))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1));
        }

        /** Đặt thẳng mốc xoá lịch sử để trục thời gian của test chính xác tới giây. */
        private void clearHistoryOf(String conversationId, String userId, Instant at) {
            jdbc.update("UPDATE conversation_members SET history_cleared_at = ? "
                            + "WHERE conversation_id = ? AND user_id = ?",
                    java.sql.Timestamp.from(at), conversationId, userId);
        }

        private void saveFileMessage(String conversationId, String senderId, String fileName, Instant when) {
            var msg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12),
                    conversationId, senderId, null, "file", null, when);
            msg.setAttachmentName(fileName);
            msg.setAttachmentMime("application/octet-stream");
            msg.setAttachmentSize(1024L);
            messageRepo.save(msg);
            jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(when), msg.getId());
        }
    }

    @Nested
    @DisplayName("GET /api/search — Duyệt từng hội thoại của người xem (khớp chuỗi con)")
    class PerConversationScan {

        @Test
        // Mỗi hội thoại tự cắt trước (LATERAL … LIMIT) rồi mới gộp — phải gộp theo thời gian TOÀN CỤC
        @DisplayName("Tin khớp ở nhiều hội thoại → tab Tất cả trả đúng 5 tin mới nhất, xen kẽ giữa các hội thoại")
        void all_matchesAcrossConversations_mergedNewestFirstThenCapped() throws Exception {
            // given — tin của Bob và Carol xen kẽ nhau theo thời gian
            var bob = seedDm("bob", "Bob");
            var carol = seedDm("carol", "Carol");
            String bobConv = conversationIdOf(bob.getId());
            String carolConv = conversationIdOf(carol.getId());
            Instant now = Instant.now();
            for (int i = 1; i <= 4; i++) {
                saveMessage(bobConv, bob.getId(), "kw bob " + i, now.minusSeconds(60L * (2 * i - 1)));
                saveMessage(carolConv, carol.getId(), "kw carol " + i, now.minusSeconds(60L * (2 * i)));
            }

            // when / then
            mvc.perform(get("/api/search")
                            .param("q", "kw")
                            .param("scope", "all")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(SearchService.PREVIEW_LIMIT))
                    .andExpect(jsonPath("$.messages[0].snippet").value("kw bob 1"))
                    .andExpect(jsonPath("$.messages[1].snippet").value("kw carol 1"))
                    .andExpect(jsonPath("$.messages[2].snippet").value("kw bob 2"))
                    .andExpect(jsonPath("$.messages[3].snippet").value("kw carol 2"))
                    .andExpect(jsonPath("$.messages[4].snippet").value("kw bob 3"));
        }

        @Test
        @DisplayName("Từ khoá 2 ký tự vẫn khớp chuỗi con ở bất kỳ vị trí nào trong tin")
        void messages_twoCharacterQuery_matchesSubstringAnywhere() throws Exception {
            // given
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, bob.getId(), "ok nhé", Instant.now().minusSeconds(30));
            saveMessage(convId, bob.getId(), "đặt sổ Book rồi", Instant.now().minusSeconds(20));
            saveMessage(convId, bob.getId(), "không liên quan", Instant.now().minusSeconds(10));

            // when / then
            mvc.perform(get("/api/search")
                            .param("q", "ok")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(2));
        }

        @Test
        @DisplayName("Query '_' chỉ khớp tin chứa đúng ký tự '_' — không phải ký tự đại diện")
        void messages_underscoreQuery_matchesLiteralUnderscoreOnly() throws Exception {
            // given
            var bob = seedDm("bob", "Bob");
            String convId = conversationIdOf(bob.getId());
            saveMessage(convId, bob.getId(), "file_v2.txt", Instant.now().minusSeconds(20));
            saveMessage(convId, bob.getId(), "a", Instant.now().minusSeconds(10));

            // when / then
            mvc.perform(get("/api/search")
                            .param("q", "_")
                            .param("scope", "messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messages.length()").value(1))
                    .andExpect(jsonPath("$.messages[0].snippet").value("file_v2.txt"));
        }
    }

    @Nested
    @DisplayName("Auth 401")
    class Auth {

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void missingToken() throws Exception {
            mvc.perform(get("/api/search").param("q", "a"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }

        @Test
        @DisplayName("Token sai → 401 UNAUTHENTICATED")
        void invalidToken() throws Exception {
            mvc.perform(get("/api/search")
                            .param("q", "a")
                            .header("Authorization", "Bearer invalid"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }
}
