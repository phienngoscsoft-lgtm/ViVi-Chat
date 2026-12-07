package com.example.chat.chat.dm;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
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
import org.springframework.test.web.servlet.MvcResult;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class DmControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;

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

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/chat/dm/{peerId}/messages — Send")
    class Send {

        @Nested
        @DisplayName("Người nhận đã bị khoá tài khoản")
        class DeactivatedPeer {

            @Test
            @DisplayName("Gửi tin cho người đã bị khoá → 403 PEER_DEACTIVATED, không lưu gì")
            void sendToDeactivatedPeer_returns403() throws Exception {
                deactivate(bobId);
                var body = Map.of("text", "còn đó không?", "clientMessageId", "cm-locked-1");

                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(body)))
                        .andExpect(status().isForbidden())
                        .andExpect(jsonPath("$.error").value("PEER_DEACTIVATED"));

                assertThat(messageRepo.count()).as("không tin nhắn nào được lưu").isZero();
            }

            @Test
            @DisplayName("Mở khoá người nhận → gửi lại được ngay")
            void sendAfterPeerReactivated_succeeds() throws Exception {
                deactivate(bobId);
                reactivate(bobId);
                var body = Map.of("text", "chào lại nhé", "clientMessageId", "cm-unlocked-1");

                MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(body)))
                        .andExpect(request().asyncStarted())
                        .andReturn();

                mvc.perform(asyncDispatch(async)).andExpect(status().isOk());
                assertThat(messageRepo.count()).isEqualTo(1);
            }

            @Test
            @DisplayName("Thông tin hội thoại báo peer đã bị khoá → client vô hiệu ô soạn tin")
            void conversationInfo_reportsPeerInactive() throws Exception {
                deactivate(bobId);

                mvc.perform(get("/api/chat/dm/" + bobId + "/info")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.peer.active").value(false));
            }

            private void deactivate(String userId) {
                var user = userJpa.findById(userId).orElseThrow();
                user.setDeactivatedAt(Instant.now());
                userJpa.save(user);
            }

            private void reactivate(String userId) {
                var user = userJpa.findById(userId).orElseThrow();
                user.setDeactivatedAt(null);
                userJpa.save(user);
            }
        }

        @Nested
        @DisplayName("Happy path")
        class Happy {

            @Test
            @DisplayName("Gửi tin hợp lệ → 200 + payload đúng + tin được lưu DB + publish lên đúng channel")
            void sendsAndPersistsAndPublishes() throws Exception {
                var body = Map.of("text", "hello bob", "clientMessageId", "cm-001");

                MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(body)))
                        .andExpect(request().asyncStarted())
                        .andReturn();

                mvc.perform(asyncDispatch(async))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.id").isString())
                        .andExpect(jsonPath("$.from").value(aliceId))
                        .andExpect(jsonPath("$.to").value(bobId))
                        .andExpect(jsonPath("$.text").value("hello bob"))
                        .andExpect(jsonPath("$.ts").isNumber())
                        .andExpect(jsonPath("$.clientMessageId").value("cm-001"));

                assertThat(messageRepo.count()).isEqualTo(1);

                // Channel name = "chat:dm:" + sorted(aliceId, bobId)
                String expectedChannel = "chat:dm:" + (aliceId.compareTo(bobId) <= 0
                        ? aliceId + "_" + bobId
                        : bobId + "_" + aliceId);
                verify(centrifugoClient).publish(eq(expectedChannel), any());
            }

            @Test
            @DisplayName("Retry cùng clientMessageId → trả cùng message.id (idempotent — FR-025)")
            void idempotentRetry() throws Exception {
                var body = Map.of("text", "first send", "clientMessageId", "cm-dup");

                String firstId = sendAndExtractId(body);
                String secondId = sendAndExtractId(body);

                assertThat(secondId).isEqualTo(firstId);
                assertThat(messageRepo.count()).isEqualTo(1);
            }

            private String sendAndExtractId(Map<String, ?> body) throws Exception {
                MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(body)))
                        .andExpect(request().asyncStarted())
                        .andReturn();
                MvcResult res = mvc.perform(asyncDispatch(async))
                        .andExpect(status().isOk())
                        .andReturn();
                return json.readTree(res.getResponse().getContentAsString()).get("id").asText();
            }
        }

        @Nested
        @DisplayName("Auth")
        class Auth {

            @Test
            @DisplayName("Thiếu Authorization header → 401")
            void missingToken() throws Exception {
                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"text\":\"x\"}"))
                        .andExpect(status().isUnauthorized())
                        .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
            }

            @Test
            @DisplayName("Token sai → 401")
            void invalidToken() throws Exception {
                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer not-a-jwt")
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"text\":\"x\"}"))
                        .andExpect(status().isUnauthorized());
            }
        }

        @Nested
        @DisplayName("Validation")
        class Validation {

            @Test
            @DisplayName("text rỗng + không attachment → 400 EMPTY_MESSAGE (feature 008 nới @NotBlank để cho phép tin attachment-only)")
            void emptyText() throws Exception {
                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"text\":\"\"}"))
                        .andExpect(status().isBadRequest())
                        .andExpect(jsonPath("$.error").value("EMPTY_MESSAGE"));
            }

            @Test
            @DisplayName("text > 4000 ký tự → 400 VALIDATION_FAILED + message tiếng Việt nêu rõ giới hạn")
            void textTooLong() throws Exception {
                String tooLong = "a".repeat(4001);
                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(Map.of("text", tooLong))))
                        .andExpect(status().isBadRequest())
                        .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"))
                        .andExpect(jsonPath("$.message").value("text: Tin nhắn tối đa 4000 ký tự"));
            }

            @Test
            @DisplayName("SEC-14: nhãn vị trí > 200 ký tự → 400 VALIDATION_FAILED, không lưu gì")
            void locationLabelTooLong_returns400() throws Exception {
                var location = Map.of("latitude", 21.0, "longitude", 105.8, "label", "a".repeat(201));

                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(Map.of("location", location))))
                        .andExpect(status().isBadRequest())
                        .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));

                assertThat(messageRepo.count()).as("không tin nhắn nào được lưu").isZero();
            }

            @Test
            @DisplayName("SEC-14: tên danh thiếp > 255 ký tự → 400 VALIDATION_FAILED")
            void contactDisplayNameTooLong_returns400() throws Exception {
                var contact = Map.of("userId", bobId, "username", "bob", "displayName", "b".repeat(256));

                mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(Map.of("contact", contact))))
                        .andExpect(status().isBadRequest())
                        .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
            }

            @Test
            @DisplayName("text đúng 4000 ký tự (biên) → 200, tin được gửi")
            void textAtExactLimit() throws Exception {
                String atLimit = "a".repeat(4000);

                MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(Map.of("text", atLimit))))
                        .andExpect(request().asyncStarted())
                        .andReturn();

                mvc.perform(asyncDispatch(async))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.text").value(atLimit));
            }
        }

        @Nested
        @DisplayName("Domain")
        class Domain {

            @Test
            @DisplayName("peerId = chính mình → 400 INVALID_PEER (FR-024)")
            void selfDm() throws Exception {
                mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"text\":\"x\"}"))
                        .andExpect(status().isBadRequest())
                        .andExpect(jsonPath("$.error").value("INVALID_PEER"));
            }

            @Test
            @DisplayName("peerId không tồn tại → 404 NOT_FOUND")
            void peerNotFound() throws Exception {
                mvc.perform(post("/api/chat/dm/u_doesnotexist/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"text\":\"x\"}"))
                        .andExpect(status().isNotFound())
                        .andExpect(jsonPath("$.error").value("NOT_FOUND"));
            }
        }
    }

    @Nested
    @DisplayName("GET /api/chat/dm/{peerId}/messages — History")
    class History {

        @Nested
        @DisplayName("Happy path")
        class Happy {

            @Test
            @DisplayName("Lấy trang đầu — order desc theo ts, hasMore=false khi tin ít hơn limit")
            void firstPageDescOrder() throws Exception {
                // Gửi 3 tin với delay nhỏ để ts khác nhau (ms granularity)
                sendDm(aliceToken, bobId, "msg-1", "cm-1");
                Thread.sleep(10);
                sendDm(aliceToken, bobId, "msg-2", "cm-2");
                Thread.sleep(10);
                sendDm(aliceToken, bobId, "msg-3", "cm-3");

                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(3))
                        .andExpect(jsonPath("$.items[0].text").value("msg-3"))
                        .andExpect(jsonPath("$.items[1].text").value("msg-2"))
                        .andExpect(jsonPath("$.items[2].text").value("msg-1"))
                        .andExpect(jsonPath("$.hasMore").value(false));
            }

            @Test
            @DisplayName("Lấy lịch sử KHÔNG đánh dấu đã đọc — unread của người xem giữ nguyên (prefetch không xoá badge)")
            void fetchingHistoryDoesNotMarkRead() throws Exception {
                // given — Bob gửi cho Alice → Alice có tin chưa đọc
                var bobToken = jwt.issue(bobId, "bob");
                sendDm(bobToken, aliceId, "hi Alice", "cm-b1");

                // when — Alice CHỈ lấy lịch sử (không gọi POST /read)
                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(1));

                // then — mốc đọc của Alice VẪN chưa được đặt → hội thoại vẫn chưa đọc
                var conv = conversationRepo.findByDmKey(
                        ChannelNames.dmKey(aliceId, bobId)).orElseThrow();
                var member = memberRepo.findById(
                        new com.example.chat.chat.conversation.ConversationMemberEntity.Key(
                                conv.getId(), aliceId)).orElseThrow();
                assertThat(member.getLastReadAt())
                        .as("lấy lịch sử là thao tác đọc dữ liệu, không được đánh dấu đã đọc")
                        .isNull();
            }

            @Test
            @DisplayName("Paginate qua param 'before' — không trùng tin")
            void paginateBefore() throws Exception {
                for (int i = 1; i <= 5; i++) {
                    sendDm(aliceToken, bobId, "msg-" + i, "cm-" + i);
                    Thread.sleep(5);
                }

                MvcResult firstPage = mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("limit", "2")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(2))
                        .andExpect(jsonPath("$.hasMore").value(true))
                        .andReturn();

                String nextBefore = json.readTree(firstPage.getResponse().getContentAsString())
                        .get("nextBefore").asText();

                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("limit", "2")
                                .param("before", nextBefore)
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(2))
                        // 2 trang đầu cover msg-5, msg-4 và msg-3, msg-2 — không trùng
                        .andExpect(jsonPath("$.items[0].text").value("msg-3"))
                        .andExpect(jsonPath("$.items[1].text").value("msg-2"));
            }

            @Test
            @DisplayName("Paginate qua param 'before' với tin nhắn cùng millisecond timestamp — không trùng và không mất tin")
            void sameMillisecondPagination() throws Exception {
                Instant now = Instant.now();
                sendDm(aliceToken, bobId, "warmup", "cm-warm");
                var conv = conversationRepo.findByDmKey(com.example.chat.chat.dm.ChannelNames.dmKey(aliceId, bobId)).orElseThrow();
                
                messageRepo.deleteAll();

                var m1 = new MessageEntity("m_test_1", conv.getId(), aliceId, "cm-1", "text", "msg-1", now);
                var m2 = new MessageEntity("m_test_2", conv.getId(), aliceId, "cm-2", "text", "msg-2", now);
                var m3 = new MessageEntity("m_test_3", conv.getId(), aliceId, "cm-3", "text", "msg-3", now);
                messageRepo.save(m1);
                messageRepo.save(m2);
                messageRepo.save(m3);

                MvcResult firstPage = mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("limit", "2")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(2))
                        .andExpect(jsonPath("$.items[0].text").value("msg-3"))
                        .andExpect(jsonPath("$.items[1].text").value("msg-2"))
                        .andExpect(jsonPath("$.hasMore").value(true))
                        .andReturn();

                String nextBefore = json.readTree(firstPage.getResponse().getContentAsString())
                        .get("nextBefore").asText();
                assertThat(nextBefore).isEqualTo("m_test_2");

                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("limit", "2")
                                .param("before", nextBefore)
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(1))
                        .andExpect(jsonPath("$.items[0].text").value("msg-1"))
                        .andExpect(jsonPath("$.hasMore").value(false));
            }
        }

        @Nested
        @DisplayName("Nhảy tới tin qua param 'until'")
        class JumpUntil {

            @Test
            @DisplayName("until = tin cũ nhất → MỘT request trả liền mạch tới tin mới nhất, hasMore=false")
            void untilOldest_returnsWholeWindowInOneRequest() throws Exception {
                // given — 5 tin, mốc là tin cũ nhất
                for (int i = 1; i <= 5; i++) {
                    sendDm(aliceToken, bobId, "msg-" + i, "cm-" + i);
                    Thread.sleep(5);
                }
                String oldestId = messageIdOf("msg-1");

                // when / then — không phải lặp phân trang: trả đủ 5 tin, mới → cũ
                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("until", oldestId)
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(5))
                        .andExpect(jsonPath("$.items[0].text").value("msg-5"))
                        .andExpect(jsonPath("$.items[4].text").value("msg-1"))
                        .andExpect(jsonPath("$.hasMore").value(false));
            }

            @Test
            @DisplayName("until = tin ở giữa → chỉ trả từ mốc trở lên, hasMore=true cho phần cũ hơn")
            void untilMiddle_stopsAtAnchorAndReportsMore() throws Exception {
                for (int i = 1; i <= 5; i++) {
                    sendDm(aliceToken, bobId, "msg-" + i, "cm-" + i);
                    Thread.sleep(5);
                }
                String middleId = messageIdOf("msg-3");

                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("until", middleId)
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(3))
                        .andExpect(jsonPath("$.items[0].text").value("msg-5"))
                        .andExpect(jsonPath("$.items[2].text").value("msg-3"))
                        .andExpect(jsonPath("$.hasMore").value(true))
                        .andExpect(jsonPath("$.nextBefore").value(middleId));
            }

            @Test
            @DisplayName("Tin có nhắc tên → `text` giữ <@userId> cho khung chat, `previewText` là bản đã dịch")
            void mentionMessage_keepsRawTextAndAddsResolvedPreview() throws Exception {
                // given — client gửi lượt nhắc dưới dạng tham chiếu
                sendDm(aliceToken, bobId, "<@" + bobId + "> xem giúp nhé", "cm-mention");

                // when / then — hai trường phục vụ hai chỗ khác nhau: khung chat tự
                // dịch tham chiếu để ra BIỆT DANH người xem đặt, còn dòng xem trước
                // và thông báo dùng bản server dựng sẵn.
                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items[0].text")
                                .value("<@" + bobId + "> xem giúp nhé"))
                        .andExpect(jsonPath("$.items[0].previewText")
                                .value("@Bob xem giúp nhé"));
            }

            @Test
            @DisplayName("until trỏ tin không tồn tại → 404 (client biết tin đã bị xoá thay vì chờ vô ích)")
            void untilUnknownMessage_returns404() throws Exception {
                sendDm(aliceToken, bobId, "msg-1", "cm-1");

                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("until", "m_khong_ton_tai")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isNotFound());
            }

            @Test
            @DisplayName("Nhiều người thả cảm xúc cùng một tin → lịch sử trả ĐỦ từng lượt, không đè nhau")
            void historyKeepsReactionsOfEveryUser() throws Exception {
                // given — Alice gửi một tin, rồi Alice thả 👍 và Bob thả ❤️ lên chính tin đó
                var bobToken = jwt.issue(bobId, "bob");
                sendDm(aliceToken, bobId, "photo-1", "cm-r1");
                String messageId = messageIdOf("photo-1");
                setReaction(aliceToken, messageId, "👍");
                setReaction(bobToken, messageId, "❤️");

                // when — Alice tải lại lịch sử (đúng đường đi của F5 / mở lại hội thoại)
                MvcResult res = mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items[0].reactions.length()").value(2))
                        .andReturn();

                // then — hai lượt thuộc hai user khác nhau, giữ nguyên emoji của từng người
                // Đọc bằng UTF-8 tường minh: getContentAsString() dùng charset mặc
                // định của response nên emoji nhiều byte về sai mặt chữ.
                var body = new String(res.getResponse().getContentAsByteArray(),
                        java.nio.charset.StandardCharsets.UTF_8);
                var reactions = json.readTree(body).get("items").get(0).get("reactions");
                var byUser = new java.util.HashMap<String, String>();
                for (var r : reactions) {
                    byUser.put(r.get("userId").asText(), r.get("emoji").asText());
                }
                assertThat(byUser)
                        .as("mỗi người một lượt riêng — người thả sau không ghi đè người trước")
                        .containsEntry(aliceId, "👍")
                        .containsEntry(bobId, "❤️");
            }

            private void setReaction(String token, String messageId, String emoji) throws Exception {
                mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                                .put("/api/chat/messages/" + messageId + "/reactions/me")
                                .header("Authorization", "Bearer " + token)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(Map.of("emoji", emoji))))
                        .andExpect(status().isOk());
            }

            /** Lấy id tin theo nội dung — history là nguồn duy nhất trả id ra ngoài. */
            private String messageIdOf(String text) throws Exception {
                MvcResult res = mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .param("limit", "50")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andReturn();
                for (var node : json.readTree(res.getResponse().getContentAsString()).get("items")) {
                    if (text.equals(node.get("text").asText())) return node.get("id").asText();
                }
                throw new AssertionError("Không tìm thấy tin có nội dung: " + text);
            }
        }

        @Nested
        @DisplayName("Empty")
        class Empty {

            @Test
            @DisplayName("Chưa có hội thoại nào với peer → items rỗng, hasMore=false, pinEvents rỗng")
            void noConversationYet() throws Exception {
                mvc.perform(get("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(0))
                        .andExpect(jsonPath("$.hasMore").value(false))
                        .andExpect(jsonPath("$.pinEvents.length()").value(0));
            }
        }

        @Nested
        @DisplayName("Auth")
        class Auth {

            @Test
            @DisplayName("Thiếu token → 401")
            void missingToken() throws Exception {
                mvc.perform(get("/api/chat/dm/" + bobId + "/messages"))
                        .andExpect(status().isUnauthorized());
            }
        }
    }

    private void sendDm(String token, String peerId, String text, String clientId) throws Exception {
        var body = Map.of("text", text, "clientMessageId", clientId);
        MvcResult async = mvc.perform(post("/api/chat/dm/" + peerId + "/messages")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(request().asyncStarted())
                .andReturn();
        mvc.perform(asyncDispatch(async)).andExpect(status().isOk());
    }

    @Nested
    @DisplayName("POST /api/chat/dm/{peerId}/messages — Reply (US1)")
    class Reply {

        @Test
        @DisplayName("Reply tin hợp lệ → 200 + replyTo có snippet + senderName, peer nhận realtime với replyTo")
        // FR-001, FR-002
        void replyValid_returnsReplyToRefAndPublishes() throws Exception {
            // given — Alice đã gửi "tin một" cho Bob
            String aliceMsgId = sendAndGetId(aliceToken, bobId, "tin một", "cm-a1");
            String bobToken = jwt.issue(bobId, "bob");

            // when — Bob reply tin Alice
            var body = Map.of(
                    "text", "đồng ý",
                    "clientMessageId", "cm-b1",
                    "replyToMessageId", aliceMsgId);

            MvcResult async = mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then — response payload có replyTo với snippet + senderName của Alice
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.text").value("đồng ý"))
                    .andExpect(jsonPath("$.replyTo.messageId").value(aliceMsgId))
                    .andExpect(jsonPath("$.replyTo.snippet").value("tin một"))
                    .andExpect(jsonPath("$.replyTo.senderName").value("Alice"))
                    .andExpect(jsonPath("$.replyTo.isRecalled").value(false));

            // History phải hiển thị reply ref đúng cho Bob
            mvc.perform(get("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].replyTo.messageId").value(aliceMsgId))
                    .andExpect(jsonPath("$.items[0].replyTo.snippet").value("tin một"));
        }

        @Test
        @DisplayName("Reply tin nằm ngoài DM caller → 404")
        // FR-003
        void replyToMessageOutsideDm_returns404() throws Exception {
            // given — Carol gửi tin cho Alice; Bob (không phải member của DM Alice-Carol)
            // cố gắng reply tin của Carol qua DM Bob-Alice.
            var carol = saveUser("carol", "Carol");
            String carolToken = jwt.issue(carol.getId(), "carol");
            String carolMsgId = sendAndGetId(carolToken, aliceId, "Carol gửi Alice", "cm-c1");
            String bobToken = jwt.issue(bobId, "bob");

            var body = Map.of(
                    "text", "Bob cố reply qua DM Alice-Bob",
                    "clientMessageId", "cm-b2",
                    "replyToMessageId", carolMsgId);

            // Validation đồng bộ trong persistDmMessage → response 404 sync, không async.
            mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }

        @Test
        @DisplayName("Reply tin đã thu hồi → 409 REPLY_TO_RECALLED")
        // FR-004, defense-in-depth FR-015
        void replyToRecalledMessage_returns409() throws Exception {
            // given — Alice gửi tin rồi tin đó đã bị recall (set recalled_at thẳng DB
            // vì Phase 4 chưa implement endpoint recall).
            String aliceMsgId = sendAndGetId(aliceToken, bobId, "sẽ thu hồi", "cm-recall");
            var recalled = messageRepo.jdbcFindById(aliceMsgId).orElseThrow();
            recalled.setRecalledAt(Instant.now());
            recalled.setText(null);
            messageRepo.save(recalled);
            String bobToken = jwt.issue(bobId, "bob");

            // when — Bob cố reply tin đã recall (validate sync → 409 sync, không async).
            var body = Map.of(
                    "text", "tôi cố reply",
                    "clientMessageId", "cm-b3",
                    "replyToMessageId", aliceMsgId);

            mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("REPLY_TO_RECALLED"));
        }

        @Test
        @DisplayName("Snippet tự cắt 80 ký tự khi tin gốc dài 200")
        // FR-002
        void snippetTruncatedTo80Chars() throws Exception {
            String longText = "a".repeat(200);
            String aliceMsgId = sendAndGetId(aliceToken, bobId, longText, "cm-long");
            String bobToken = jwt.issue(bobId, "bob");

            var body = Map.of(
                    "text", "trả lời ngắn",
                    "clientMessageId", "cm-bshort",
                    "replyToMessageId", aliceMsgId);

            MvcResult async = mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            MvcResult res = mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andReturn();
            String snippet = json.readTree(res.getResponse().getContentAsString())
                    .get("replyTo").get("snippet").asText();
            assertThat(snippet).hasSize(80).as("snippet cắt đúng 80 ký tự");
            assertThat(snippet).isEqualTo("a".repeat(80));
        }

        @Test
        @DisplayName("replyToIsRecalled snapshot=false tại thời điểm gửi, " +
                "runtime cập nhật khi tin gốc recall sau đó")
        // FR-004 (runtime evaluation)
        void replyToIsRecalledRuntimeEvaluation() throws Exception {
            String aliceMsgId = sendAndGetId(aliceToken, bobId, "tin gốc", "cm-a2");
            String bobToken = jwt.issue(bobId, "bob");

            var body = Map.of(
                    "text", "Bob reply",
                    "clientMessageId", "cm-b4",
                    "replyToMessageId", aliceMsgId);
            MvcResult async = mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // Lần gửi đầu: snapshot isRecalled=false
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.replyTo.isRecalled").value(false))
                    .andExpect(jsonPath("$.replyTo.snippet").value("tin gốc"));

            // Sau khi recall tin gốc
            var msg = messageRepo.jdbcFindById(aliceMsgId).orElseThrow();
            msg.setRecalledAt(Instant.now());
            msg.setText(null);
            messageRepo.save(msg);

            // History trả replyTo.isRecalled=true + snippet=null
            mvc.perform(get("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].replyTo.isRecalled").value(true))
                    .andExpect(jsonPath("$.items[0].replyTo.snippet").doesNotExist());
        }

        private String sendAndGetId(String token, String peerId, String text, String clientId) throws Exception {
            var body = Map.of("text", text, "clientMessageId", clientId);
            MvcResult async = mvc.perform(post("/api/chat/dm/" + peerId + "/messages")
                            .header("Authorization", "Bearer " + token)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            MvcResult res = mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andReturn();
            return json.readTree(res.getResponse().getContentAsString()).get("id").asText();
        }
    }
}
