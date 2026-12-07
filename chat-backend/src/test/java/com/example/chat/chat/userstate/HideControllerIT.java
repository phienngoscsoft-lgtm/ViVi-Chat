package com.example.chat.chat.userstate;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.bookmark.MessageBookmarkEntity;
import com.example.chat.chat.bookmark.MessageBookmarkRepository;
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
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * IT cho hide-for-me (US3) — delete-for-me persist.
 *
 * Cover:
 *  - FR-016 ẩn tin ở phía caller
 *  - FR-017 không ảnh hưởng peer
 *  - FR-018 history filter ra tin đã hide
 *  - FR-019 KHÔNG publish lên kênh hội thoại; chỉ kênh cá nhân `system:<caller>`
 *    để các thiết bị khác của chính người thao tác đồng bộ
 *  - FR-020 batch ≤ 50
 *  - FR-021 idempotent (re-hide cùng tin) + hoàn tác được
 *  - FR-034 bookmark của tin đang ẩn thôi hiện nhưng KHÔNG bị xoá
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class HideControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private UserMessageHiddenRepository hiddenRepo;
    @Autowired private MessageBookmarkRepository bookmarkRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private String bobToken;
    private ConversationEntity dm;

    @BeforeEach
    void setUp() {
        bookmarkRepo.deleteAll();
        hiddenRepo.deleteAll();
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

    private MessageEntity seedMessage(String senderId, String text) {
        var m = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                dm.getId(), senderId, null, "text", text, Instant.now());
        return messageRepo.save(m);
    }

    @Nested
    @DisplayName("POST /api/chat/messages/{id}/hide-for-me — Single")
    class HideSingle {

        @Test
        @DisplayName("Member ẩn tin của peer → 204 + persist + history caller không trả tin (FR-016, FR-018)")
        void hideSingleHappy() throws Exception {
            var msg = seedMessage(bobId, "tin của Bob");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            assertThat(hiddenRepo.count()).isEqualTo(1);
            assertThat(hiddenRepo.existsByUserIdAndMessageId(aliceId, msg.getId())).isTrue();

            // History Alice không thấy tin (FR-018).
            mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));

            // History Bob VẪN thấy tin (FR-017).
            mvc.perform(get("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("tin của Bob"));
        }

        @Test
        @DisplayName("Hide 2 lần cùng tin → 204 cả hai lần, 1 row (idempotent FR-021)")
        void hideSingleIdempotent() throws Exception {
            var msg = seedMessage(aliceId, "x");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            assertThat(hiddenRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Hide tin đang đánh dấu → bookmark thôi hiện nhưng KHÔNG bị xoá (FR-034)")
        void hideKeepsBookmarkRowButHidesIt() throws Exception {
            // given — Alice đã đánh dấu một tin của Bob
            var msg = seedMessage(bobId, "đã bookmark");
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), Instant.now()));

            // when — Alice xoá tin đó ở phía mình
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // then — danh sách đánh dấu rỗng, nhưng row vẫn còn để hoàn tác được
            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
            assertThat(bookmarkRepo.existsByIdUserIdAndIdMessageId(aliceId, msg.getId()))
                    .as("row bookmark phải được giữ để hoàn tác ẩn trả lại đúng trạng thái cũ")
                    .isTrue();
        }

        @Test
        @DisplayName("Hoàn tác ẩn → tin trở lại lịch sử và đánh dấu hiện lại")
        void undoHideRestoresMessageAndBookmark() throws Exception {
            // given — Alice đánh dấu rồi xoá tin ở phía mình
            var msg = seedMessage(bobId, "xoá nhầm");
            bookmarkRepo.save(new MessageBookmarkEntity(aliceId, msg.getId(), Instant.now()));
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // when — hoàn tác
            mvc.perform(delete("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // then — tin quay lại lịch sử của Alice, đánh dấu hiện lại
            assertThat(hiddenRepo.count()).isZero();
            mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1));
            mvc.perform(get("/api/me/bookmarks")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1));
        }

        @Test
        @DisplayName("Hoàn tác tin chưa từng ẩn → 204, restoredCount=0 (idempotent)")
        void undoNeverHidden_isNoop() throws Exception {
            var msg = seedMessage(bobId, "chưa từng ẩn");

            mvc.perform(delete("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            assertThat(hiddenRepo.count()).isZero();
        }

        @Test
        @DisplayName("Ẩn tin chưa đọc → badge chưa đọc của tôi giảm, của peer giữ nguyên")
        void hideUnreadMessage_dropsMyUnreadCount() throws Exception {
            // given — Bob gửi 2 tin, Alice chưa đọc
            var first = seedMessage(bobId, "tin 1");
            seedMessage(bobId, "tin 2");
            mvc.perform(get("/api/conversations")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(jsonPath("$.items[0].unreadCount").value(2));

            // when — Alice xoá 1 tin ở phía mình
            mvc.perform(post("/api/chat/messages/" + first.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // then — badge của Alice còn 1; tin đã ẩn không thể "đọc" được nữa
            mvc.perform(get("/api/conversations")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].unreadCount").value(1));
        }

        @Test
        @DisplayName("Ẩn tin → chỉ publish lên kênh cá nhân system:<caller>, KHÔNG lên kênh DM (FR-017, FR-019)")
        void hidePublishesOnlyToOwnSystemChannel() throws Exception {
            var msg = seedMessage(bobId, "chỉ mình Alice ẩn");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // Thiết bị khác của Alice nhận được event để ẩn theo…
            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq("system:" + aliceId),
                    org.mockito.ArgumentMatchers.argThat(payload ->
                            payload instanceof Map<?, ?> m
                                    && "message.hidden".equals(m.get("type"))
                                    && m.get("messageIds") instanceof List<?> ids
                                    && ids.contains(msg.getId())));
            // …còn Bob thì không hay biết gì: không có event nào lên kênh DM.
            verify(centrifugoClient, never()).publish(
                    org.mockito.ArgumentMatchers.eq("chat:dm:" + dm.getDmKey()),
                    org.mockito.ArgumentMatchers.any());
            verify(centrifugoClient, never()).publish(
                    org.mockito.ArgumentMatchers.eq("system:" + bobId),
                    org.mockito.ArgumentMatchers.any());
        }

        @Test
        @DisplayName("Hoàn tác ẩn → publish message.unhidden lên kênh cá nhân")
        void undoPublishesUnhiddenEvent() throws Exception {
            var msg = seedMessage(bobId, "hoàn tác");
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            mvc.perform(delete("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            verify(centrifugoClient, timeout(2000)).publish(
                    org.mockito.ArgumentMatchers.eq("system:" + aliceId),
                    org.mockito.ArgumentMatchers.argThat(payload ->
                            payload instanceof Map<?, ?> m
                                    && "message.unhidden".equals(m.get("type"))));
        }

        @Test
        @DisplayName("Hoàn tác tin ngoài hội thoại của caller → 404")
        void undoOutsideConversation_returns404() throws Exception {
            var carol = saveUser("carol", "Carol");
            var carolToken = jwt.issue(carol.getId(), "carol");
            var msg = seedMessage(aliceId, "tin trong DM Alice-Bob");

            mvc.perform(delete("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Hide tin ngoài DM caller (caller không phải member) → 404")
        void hideOutsideDm() throws Exception {
            // Carol nằm ngoài DM Alice-Bob
            var carol = saveUser("carol", "Carol");
            var carolToken = jwt.issue(carol.getId(), "carol");
            var msg = seedMessage(aliceId, "tin trong DM Alice-Bob");

            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));

            assertThat(hiddenRepo.count()).isZero();
        }

        @Test
        @DisplayName("messageId không tồn tại → 404")
        void hideNonexistent() throws Exception {
            mvc.perform(post("/api/chat/messages/m_doesnotexist/hide-for-me")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void hideMissingToken() throws Exception {
            var msg = seedMessage(aliceId, "x");
            mvc.perform(post("/api/chat/messages/" + msg.getId() + "/hide-for-me"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }

    @Nested
    @DisplayName("POST /api/chat/messages/hide-for-me/batch — Batch")
    class HideBatch {

        @Test
        @DisplayName("Batch 5 tin hợp lệ → 200 hiddenCount=5, 5 row trong DB")
        void hideBatchHappy() throws Exception {
            var ids = List.of(
                    seedMessage(aliceId, "1").getId(),
                    seedMessage(bobId, "2").getId(),
                    seedMessage(aliceId, "3").getId(),
                    seedMessage(bobId, "4").getId(),
                    seedMessage(aliceId, "5").getId());

            mvc.perform(post("/api/chat/messages/hide-for-me/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("messageIds", ids))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.hiddenCount").value(5));

            assertThat(hiddenRepo.count()).isEqualTo(5);
        }

        @Test
        @DisplayName("Batch chứa 1 tin ngoài DM caller → toàn batch fail 404, 0 row insert (atomic)")
        void hideBatchAtomic() throws Exception {
            var carol = saveUser("carol", "Carol");
            // tạo conversation Carol-Bob để Carol có tin trong DM khác
            var convOther = saveDmConversation(carol.getId(), bobId);
            var carolMsg = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    convOther.getId(), carol.getId(), null, "text", "tin DM Carol-Bob", Instant.now());
            messageRepo.save(carolMsg);

            var aliceMsg = seedMessage(aliceId, "tin DM Alice-Bob");
            // Alice cố hide cả tin của Carol-Bob (không phải member)
            var ids = List.of(aliceMsg.getId(), carolMsg.getId());

            mvc.perform(post("/api/chat/messages/hide-for-me/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("messageIds", ids))))
                    .andExpect(status().isNotFound());

            // 0 hidden row được insert (atomic — không 1 phần)
            assertThat(hiddenRepo.count()).isZero();
        }

        @Test
        @DisplayName("Batch > 50 tin → 400 BATCH_TOO_LARGE")
        void hideBatchTooLarge() throws Exception {
            var ids = new java.util.ArrayList<String>();
            for (int i = 0; i < 51; i++) {
                ids.add(seedMessage(aliceId, "m" + i).getId());
            }

            mvc.perform(post("/api/chat/messages/hide-for-me/batch")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("messageIds", ids))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("BATCH_TOO_LARGE"));
        }
    }
}
