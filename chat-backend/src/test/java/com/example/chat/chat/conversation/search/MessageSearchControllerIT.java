package com.example.chat.chat.conversation.search;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageContentType;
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
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Map;
import java.util.UUID;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 018 — Integration test cho Search-in-Conversation
 * ({@code GET /api/chat/dm/{peerId}/search}).
 *
 * Setup: 3 user (alice ↔ bob là DM; mallory ngoài). Mỗi nhóm test seed
 * thêm dữ liệu cần thiết.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MessageSearchControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private org.springframework.jdbc.core.JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String malloryId;
    private String aliceToken;
    private String malloryToken;
    private String conversationId;
    private Instant base;

    @BeforeEach
    void seed() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var mallory = saveUser("mallory", "Mallory");
        aliceId = alice.getId();
        bobId = bob.getId();
        malloryId = mallory.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        malloryToken = jwt.issue(malloryId, "mallory");

        var dmKey = ChannelNames.dmKey(aliceId, bobId);
        var conv = conversationRepo.save(new ConversationEntity(
                "c_" + shortId(), "dm", dmKey, null, aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), bobId, "member", Instant.now()));
        conversationId = conv.getId();
        base = Instant.now().truncatedTo(ChronoUnit.SECONDS);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("Search text (scope mặc định)")
    class TextScope {

        @Test
        @DisplayName("Match substring case-insensitive — trả tin chứa keyword")
        void substringCaseInsensitive() throws Exception {
            saveText(aliceId, "Hello world", base);
            saveText(bobId, "HELLO Bob",   base.plusSeconds(1));
            saveText(aliceId, "Khác hẳn",  base.plusSeconds(2));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hello")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2));
        }

        @Test
        @DisplayName("Gõ không dấu 'hop chieu' → khớp tin nhắn viết có dấu 'Họp chiều nay'")
        void unaccentedQueryMatchesAccentedText() throws Exception {
            saveText(aliceId, "Họp chiều nay lúc 3 giờ", base);
            saveText(bobId, "Không liên quan", base.plusSeconds(1));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hop chieu")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("Họp chiều nay lúc 3 giờ"));
        }

        @Test
        @DisplayName("Gõ có dấu 'Đức' → khớp tin nhắn viết không dấu 'duc' (chiều ngược lại)")
        void accentedQueryMatchesUnaccentedText() throws Exception {
            saveText(aliceId, "gui cho duc nhe", base);

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "Đức")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("gui cho duc nhe"));
        }

        @Test
        @DisplayName("Không match → items rỗng + nextBefore null")
        void emptyResult() throws Exception {
            saveText(aliceId, "Hello", base);

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "zzzz_nothing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0))
                    .andExpect(jsonPath("$.nextBefore").doesNotExist());
        }

        @Test
        @DisplayName("Wildcard literal: q='%' không bypass filter — chỉ match tin có ký tự '%'")
        void wildcardLiteral() throws Exception {
            saveText(aliceId, "Giảm 50% sale", base);
            saveText(aliceId, "Bình thường",    base.plusSeconds(1));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "%")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("Giảm 50% sale"));
        }

        @Test
        @DisplayName("Loại tin recall + deleted")
        void excludeRecalledDeleted() throws Exception {
            saveText(aliceId, "Hello recall", base);
            var recalled = saveText(aliceId, "Hello world", base.plusSeconds(1));
            recalled.setRecalledAt(Instant.now());
            messageRepo.save(recalled);

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hello")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("Hello recall"));
        }

        @Test
        @DisplayName("Pagination cursor before: trả tin cũ hơn cursor")
        void pagination() throws Exception {
            for (int i = 0; i < 5; i++) {
                saveText(aliceId, "msg hello " + i, base.plusSeconds(i));
            }
            // Page 1: limit=2 → 2 mới nhất
            // Lấy nextBefore từ page 1 rồi gọi page 2
            var page1 = mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hello").param("limit", "2")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].text").value("msg hello 4"))
                    .andExpect(jsonPath("$.items[1].text").value("msg hello 3"))
                    .andExpect(jsonPath("$.nextBefore").exists())
                    .andReturn();
            // Page 2: dùng nextBefore
            String body1 = page1.getResponse().getContentAsString();
            String nextBefore = extractNextBefore(body1);
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hello").param("limit", "2")
                            .param("before", nextBefore)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].text").value("msg hello 2"))
                    .andExpect(jsonPath("$.items[1].text").value("msg hello 1"));
        }

        @Test
        @DisplayName("Từ khoá 2 ký tự vẫn khớp chuỗi con ở bất kỳ vị trí nào trong tin")
        void twoCharacterQuery_matchesSubstringAnywhere() throws Exception {
            saveText(aliceId, "ok nhé", base);
            saveText(bobId, "đặt sổ Book rồi", base.plusSeconds(1));
            saveText(aliceId, "không liên quan", base.plusSeconds(2));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "ok")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2));
        }

        @Test
        @DisplayName("Query '_' chỉ khớp tin chứa đúng ký tự '_' — không phải ký tự đại diện")
        void underscoreQuery_matchesLiteralUnderscoreOnly() throws Exception {
            saveText(aliceId, "file_v2.txt", base);
            saveText(bobId, "a", base.plusSeconds(1));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "_")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("file_v2.txt"));
        }

        @Test
        @DisplayName("Ảnh kèm lời nhắn chứa từ khoá → tab Tin nhắn vẫn tìm ra (khách báo sót 'Sinopec')")
        void search_imageWithCaption_matchesCaption() throws Exception {
            // given — ảnh có caption, giống tin "Em gửi delay Sinopec ..." khách báo
            saveAttachmentWithCaption(aliceId, MessageContentType.IMAGE, "image/jpeg",
                    "Em gửi delay Sinopec 26SCCI RB", base);
            saveText(bobId, "Không liên quan", base.plusSeconds(1));

            // when / then
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "sinopec")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].contentType").value("image"))
                    .andExpect(jsonPath("$.items[0].text").value("Em gửi delay Sinopec 26SCCI RB"));
        }

        @Test
        @DisplayName("Nhãn máy sinh của tin cuộc gọi/hệ thống → KHÔNG lọt vào tab Tin nhắn")
        void search_callAndSystemLabels_areExcluded() throws Exception {
            saveTyped(aliceId, MessageContentType.CALL, "Cuộc gọi thoại · 4:32", base);
            saveTyped(aliceId, MessageContentType.SYSTEM, "Cuộc gọi nhóm đã kết thúc", base.plusSeconds(1));
            saveText(bobId, "Mai gọi lại nhé, cuộc gọi bị rớt", base.plusSeconds(2));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "cuộc gọi")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].contentType").value("text"));
        }

        @Test
        @DisplayName("Tin có lượt nhắc <@userId> → text trả về đã dịch thành '@Tên', không lộ id")
        void search_messageWithMention_returnsResolvedName() throws Exception {
            saveText(bobId, "<@" + aliceId + "> Về cơ bản test trên nhóm 4 người", base);

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "nhóm 4 người")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text")
                            .value("@Alice Về cơ bản test trên nhóm 4 người"));
        }

        @Test
        @DisplayName("Gõ tên (không dấu, có @) của người được nhắc → tìm ra tin chỉ chứa lượt nhắc <@userId>")
        void search_byMentionedMemberName_matchesMentionToken() throws Exception {
            jdbc.update("UPDATE users SET display_name = ? WHERE id = ?", "Ngô Văn Phiên", aliceId);
            saveText(bobId, "<@" + aliceId + "> xem giúp nhé", base);
            saveText(bobId, "Tin không nhắc ai", base.plusSeconds(1));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "@van phien")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("@Ngô Văn Phiên xem giúp nhé"));
        }

        @Test
        @DisplayName("Người xem đã đặt tên gợi nhớ → lượt nhắc hiện tên gợi nhớ và tìm theo tên đó cũng ra")
        void search_mentionOfNicknamedMember_usesViewerNickname() throws Exception {
            jdbc.update("INSERT INTO user_nicknames (user_id, target_id, nickname) VALUES (?, ?, ?)",
                    aliceId, bobId, "Sếp Bob");
            saveText(aliceId, "<@" + bobId + "> duyệt giúp em", base);

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "sếp")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("@Sếp Bob duyệt giúp em"));
        }
    }

    @Nested
    @DisplayName("Filter senderId + date range")
    class Filters {

        @Test
        @DisplayName("senderId=alice → chỉ tin của Alice")
        void filterBySender() throws Exception {
            saveText(aliceId, "Hello A1", base);
            saveText(bobId,   "Hello B1", base.plusSeconds(1));
            saveText(aliceId, "Hello A2", base.plusSeconds(2));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hello").param("senderId", aliceId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].senderId").value(aliceId))
                    .andExpect(jsonPath("$.items[1].senderId").value(aliceId));
        }

        @Test
        @DisplayName("Date range inclusive — tin trong ngày boundary vẫn match")
        void filterByDateRange() throws Exception {
            // 2026-05-15 00:00:00 và 2026-05-15 23:59:59 đều phải match khi from=to=2026-05-15
            Instant day = Instant.parse("2026-05-15T00:00:00Z");
            saveText(aliceId, "Hello earlier", day.minusSeconds(60));
            saveText(aliceId, "Hello on day start", day);
            saveText(aliceId, "Hello on day end", day.plusSeconds(86399));
            saveText(aliceId, "Hello next day", day.plusSeconds(86400 + 60));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hello")
                            .param("from", "2026-05-15").param("to", "2026-05-15")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2));
        }
    }

    @Nested
    @DisplayName("Search file (scope=file)")
    class FileScope {

        @Test
        @DisplayName("scope=file match attachment_name, không động tin text")
        void fileMatch() throws Exception {
            saveText(aliceId, "Hello world", base);
            saveFile(aliceId, "Report-Q1.pdf", base.plusSeconds(1));
            saveFile(aliceId, "Picture.jpg",   base.plusSeconds(2));

            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "report").param("scope", "file")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].attachmentName").value("Report-Q1.pdf"));
        }
    }

    @Nested
    @DisplayName("Search in Self-Store (Tài liệu của tôi) and Group Room")
    class SelfStoreAndRoomScope {

        @Test
        @DisplayName("Search trong kho cá nhân 'Tài liệu của tôi' qua selfDmKey (peerId = aliceId)")
        void searchSelfStoreByUserId() throws Exception {
            var selfKey = ChannelNames.selfDmKey(aliceId);
            var selfConv = conversationRepo.save(new ConversationEntity(
                    "c_" + shortId(), "self", selfKey, null, aliceId, Instant.now()));
            memberRepo.save(new ConversationMemberEntity(selfConv.getId(), aliceId, "member", Instant.now()));

            var m = new MessageEntity(
                    "m_" + shortId(), selfConv.getId(), aliceId, null,
                    MessageContentType.TEXT, "Báo cáo doanh thu", base);
            messageRepo.save(m);

            mvc.perform(get("/api/chat/dm/" + aliceId + "/search")
                            .param("q", "doanh thu")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("Báo cáo doanh thu"));
        }

        @Test
        @DisplayName("Search trong kho cá nhân qua conversationId (peerId = c_...)")
        void searchSelfStoreByConversationId() throws Exception {
            var selfKey = ChannelNames.selfDmKey(aliceId);
            var selfConv = conversationRepo.save(new ConversationEntity(
                    "c_" + shortId(), "self", selfKey, null, aliceId, Instant.now()));
            memberRepo.save(new ConversationMemberEntity(selfConv.getId(), aliceId, "member", Instant.now()));

            var m = new MessageEntity(
                    "m_" + shortId(), selfConv.getId(), aliceId, null,
                    MessageContentType.TEXT, "Tài liệu quan trọng", base);
            messageRepo.save(m);

            mvc.perform(get("/api/chat/dm/" + selfConv.getId() + "/search")
                            .param("q", "quan trọng")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("Tài liệu quan trọng"));
        }
    }

    @Nested
    @DisplayName("Validation + Auth")
    class Guard {

        @Test
        @DisplayName("Thiếu 'q' → 400 VALIDATION_FAILED")
        void missingQ() throws Exception {
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("q rỗng/whitespace → 400")
        void blankQ() throws Exception {
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "   ")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("q > 100 ký tự → 400")
        void tooLong() throws Exception {
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "a".repeat(101))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
        }

        @Test
        @DisplayName("DM chưa tồn tại (Mallory search Mallory↔Alice) → 200 items rỗng")
        void emptyWhenDmNotYetCreated() throws Exception {
            // Mallory chưa có DM với Alice → không phải tin "đã gửi" nào tồn tại.
            // Endpoint peer-based: viewer luôn là member của DM(viewer, peer),
            // nên không có case 403 thuần — chỉ có empty khi DM chưa tồn tại.
            mvc.perform(get("/api/chat/dm/" + aliceId + "/search")
                            .param("q", "hello")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0))
                    .andExpect(jsonPath("$.nextBefore").doesNotExist());
        }

        @Test
        @DisplayName("Thiếu Authorization → 401")
        void noAuth() throws Exception {
            mvc.perform(get("/api/chat/dm/" + bobId + "/search").param("q", "x"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Search peerId không tồn tại → 404")
        void unknownPeer() throws Exception {
            mvc.perform(get("/api/chat/dm/u_doesnotexist/search")
                            .param("q", "x")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("Xoá lịch sử phía tôi (history_cleared_at)")
    class ClearedHistory {

        // Trục thời gian: tin cũ → mốc xoá lịch sử của Alice → tin mới.
        private final Instant beforeClear = Instant.now().minusSeconds(120);
        private final Instant clearedAt = Instant.now().minusSeconds(60);
        private final Instant afterClear = Instant.now().minusSeconds(30);

        @Test
        // Rà soát DB 2026-09-26: tìm trong hội thoại từng bỏ qua mốc xoá lịch sử
        @DisplayName("Đã xoá lịch sử → tìm trong hội thoại chỉ ra tin gửi SAU mốc xoá")
        void search_afterClearingHistory_returnsOnlyMessagesAfterClear() throws Exception {
            // given
            saveText(bobId, "hẹn gặp lúc 9h", beforeClear);
            clearHistoryOf(aliceId, clearedAt);
            saveText(bobId, "hẹn gặp lúc 10h", afterClear);

            // when / then
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hẹn gặp")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("hẹn gặp lúc 10h"));
        }

        @Test
        @DisplayName("Đã xoá lịch sử → tìm tệp trong hội thoại không ra tệp gửi TRƯỚC mốc xoá")
        void searchFiles_afterClearingHistory_hidesOlderFiles() throws Exception {
            // given
            saveFile(bobId, "hop-dong-cu.pdf", beforeClear);
            clearHistoryOf(aliceId, clearedAt);

            // when / then
            mvc.perform(get("/api/chat/dm/" + bobId + "/search")
                            .param("q", "hop-dong").param("scope", "file")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Xoá lịch sử chỉ ở phía người xoá → đối phương vẫn tìm ra tin cũ")
        void search_byPeerOfUserWhoCleared_stillFindsOldMessages() throws Exception {
            // given
            saveText(bobId, "hẹn gặp lúc 9h", beforeClear);
            clearHistoryOf(aliceId, clearedAt);

            // when / then — Bob tìm trong DM với Alice
            mvc.perform(get("/api/chat/dm/" + aliceId + "/search")
                            .param("q", "hẹn gặp")
                            .header("Authorization", "Bearer " + jwt.issue(bobId, "bob")))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1));
        }
    }

    // ─── Helpers ──────────────────────────────────────────────────────

    /** Đặt thẳng mốc xoá lịch sử để trục thời gian của test chính xác tới giây. */
    private void clearHistoryOf(String userId, Instant clearedAt) {
        jdbc.update("UPDATE conversation_members SET history_cleared_at = ? "
                        + "WHERE conversation_id = ? AND user_id = ?",
                java.sql.Timestamp.from(clearedAt), conversationId, userId);
    }

    private UserEntity saveUser(String username, String displayName) {
        return userJpa.save(new UserEntity(
                "u_" + shortId(), username,
                "$2a$10$dummyhashfortests0000000000000000000000000000",
                displayName, Instant.now()));
    }

    private MessageEntity saveText(String senderId, String text, Instant createdAt) {
        var m = new MessageEntity(
                "m_" + shortId(), conversationId, senderId, null,
                MessageContentType.TEXT, text, createdAt);
        var msg = messageRepo.save(m);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(createdAt), msg.getId());
        return msg;
    }

    private MessageEntity saveTyped(String senderId, String contentType, String text, Instant createdAt) {
        var m = new MessageEntity(
                "m_" + shortId(), conversationId, senderId, null, contentType, text, createdAt);
        var msg = messageRepo.save(m);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(createdAt), msg.getId());
        return msg;
    }

    private MessageEntity saveAttachmentWithCaption(String senderId, String contentType, String mime,
                                                    String caption, Instant createdAt) {
        var m = new MessageEntity(
                "m_" + shortId(), conversationId, senderId, null, contentType, caption, createdAt);
        m.setAttachmentUrl("http://example.com/photo.jpg");
        m.setAttachmentName("photo.jpg");
        m.setAttachmentMime(mime);
        m.setAttachmentSize(2048L);
        var msg = messageRepo.save(m);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(createdAt), msg.getId());
        return msg;
    }

    private MessageEntity saveFile(String senderId, String name, Instant createdAt) {
        var m = new MessageEntity(
                "m_" + shortId(), conversationId, senderId, null,
                MessageContentType.FILE, null, createdAt);
        m.setAttachmentUrl("http://example.com/" + name);
        m.setAttachmentName(name);
        m.setAttachmentMime("application/pdf");
        m.setAttachmentSize(1024L);
        var msg = messageRepo.save(m);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(createdAt), msg.getId());
        return msg;
    }

    private static String shortId() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }

    /** Extract field nextBefore từ JSON response. */
    private static String extractNextBefore(String json) {
        // Format: "nextBefore":"2026-05-19T..."
        int idx = json.indexOf("\"nextBefore\":\"");
        if (idx < 0) return null;
        int start = idx + "\"nextBefore\":\"".length();
        int end = json.indexOf("\"", start);
        return end < 0 ? null : json.substring(start, end);
    }
}
