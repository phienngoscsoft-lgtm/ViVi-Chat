package com.example.chat.chat.mydocuments;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.forward.MessageForwardBatchRepository;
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
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 030 — IT cho kho cá nhân "My Documents".
 *
 * <p>Cover FR-001 (kho là duy nhất), FR-002 (tạo lazy), FR-004 (không xoá được),
 * FR-008 (lưu một chạm), FR-011 (loại nội dung không lưu được).
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MyDocumentsControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private ConversationEntity dmAliceBob;

    @BeforeEach
    void setUp() {
        batchRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice", "Alice").getId();
        bobId = saveUser("bob", "Bob").getId();
        aliceToken = jwt.issue(aliceId, "alice");
        dmAliceBob = saveDmConversation(aliceId, bobId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("GET /api/me/documents — lấy kho cá nhân")
    class GetStore {

        @Test
        // FR-002: kho được tạo tự động ở lần cần đến đầu tiên
        @DisplayName("Chưa từng có kho → tạo mới và trả conversationId kiểu self")
        void getStore_firstCall_createsStore() throws Exception {
            mvc.perform(get("/api/me/documents").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.type").value("self"))
                    .andExpect(jsonPath("$.conversationId").isNotEmpty());

            var stores = conversationRepo.findAll().stream()
                    .filter(ConversationEntity::isSelf).toList();
            assertThat(stores).as("đúng một kho được tạo cho Alice").hasSize(1);
            assertThat(stores.get(0).getOwnerId()).isEqualTo(aliceId);
        }

        @Test
        // FR-001: mỗi người dùng có đúng một kho
        @DisplayName("Gọi hai lần → cùng một conversationId, không tạo kho thứ hai")
        void getStore_calledTwice_returnsSameStore() throws Exception {
            String first = extractStoreId();
            String second = extractStoreId();

            assertThat(second).isEqualTo(first);
            assertThat(conversationRepo.findAll().stream().filter(ConversationEntity::isSelf))
                    .hasSize(1);
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void getStore_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/me/documents"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        // FR-005: kho của mỗi người là riêng biệt
        @DisplayName("Hai tài khoản khác nhau → hai kho khác nhau")
        void getStore_differentUsers_getDifferentStores() throws Exception {
            String aliceStore = extractStoreId();
            String bobToken = jwt.issue(bobId, "bob");

            var bobResult = mvc.perform(get("/api/me/documents")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk()).andReturn();
            String bobStore = json.readTree(bobResult.getResponse().getContentAsString())
                    .get("conversationId").asText();

            assertThat(bobStore).isNotEqualTo(aliceStore);
        }
    }

    @Nested
    @DisplayName("POST /api/me/documents/saves — lưu vào kho")
    class Save {

        @Test
        // FR-008: lưu một tin nhắn từ hội thoại bất kỳ vào kho
        @DisplayName("Lưu một tin text → 200 + bản sao nằm trong kho, giữ dấu vết tin gốc")
        void save_textMessage_copiesIntoStore() throws Exception {
            var source = seedMessage(dmAliceBob, bobId, "Số tài khoản 123456");

            mvc.perform(post("/api/me/documents/saves")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody(source.getId(), "batch-1")))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.created[0].forwardedFromMessageId")
                            .value(source.getId()));

            var store = onlySelfStore();
            var copies = messageRepo.findAll().stream()
                    .filter(m -> store.getId().equals(m.getConversationId())).toList();
            assertThat(copies).hasSize(1);
            assertThat(copies.get(0).getText()).isEqualTo("Số tài khoản 123456");
            assertThat(copies.get(0).getSenderId())
                    .as("người lưu là chủ kho, không phải người gửi tin gốc")
                    .isEqualTo(aliceId);
        }

        @Test
        // FR-008: idempotent theo clientBatchId để retry mạng không tạo bản sao thừa
        @DisplayName("Gửi lại cùng clientBatchId → không tạo bản sao thứ hai")
        void save_sameClientBatchId_isIdempotent() throws Exception {
            var source = seedMessage(dmAliceBob, bobId, "giữ lại cái này");

            mvc.perform(post("/api/me/documents/saves")
                    .header("Authorization", "Bearer " + aliceToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(saveBody(source.getId(), "batch-retry"))).andExpect(status().isOk());
            mvc.perform(post("/api/me/documents/saves")
                    .header("Authorization", "Bearer " + aliceToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(saveBody(source.getId(), "batch-retry"))).andExpect(status().isOk());

            var store = onlySelfStore();
            assertThat(messageRepo.findAll().stream()
                    .filter(m -> store.getId().equals(m.getConversationId())))
                    .hasSize(1);
        }

        @Test
        // FR-002: kho tự sinh ngay ở thao tác lưu đầu tiên
        @DisplayName("Chưa từng mở kho mà lưu luôn → kho được tạo tự động")
        void save_withoutOpeningStoreFirst_createsStore() throws Exception {
            var source = seedMessage(dmAliceBob, bobId, "lưu ngay");

            mvc.perform(post("/api/me/documents/saves")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody(source.getId(), "batch-auto")))
                    .andExpect(status().isOk());

            assertThat(conversationRepo.findAll().stream().filter(ConversationEntity::isSelf))
                    .hasSize(1);
        }

        @Test
        // FR-011: tin đã thu hồi không lưu được
        @DisplayName("Lưu tin đã thu hồi → 409 MESSAGE_RECALLED, kho không có gì")
        void save_recalledMessage_returns409() throws Exception {
            var source = seedMessage(dmAliceBob, bobId, "lỡ tay");
            source.setRecalledAt(Instant.now());
            messageRepo.save(source);

            mvc.perform(post("/api/me/documents/saves")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody(source.getId(), "batch-recalled")))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("MESSAGE_RECALLED"));
        }

        @Test
        // FR-011: tin hệ thống không phải nội dung người dùng nên không lưu được
        @DisplayName("Lưu tin hệ thống → 400 SAVE_NOT_SUPPORTED")
        void save_systemMessage_returns400() throws Exception {
            var source = seedMessage(dmAliceBob, bobId, "Nhóm đã được tạo",
                    MessageContentType.SYSTEM);

            mvc.perform(post("/api/me/documents/saves")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody(source.getId(), "batch-system")))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("SAVE_NOT_SUPPORTED"));
        }

        @Test
        // FR-011: nhật ký cuộc gọi gắn với hội thoại gốc nên không lưu được
        @DisplayName("Lưu nhật ký cuộc gọi → 400 SAVE_NOT_SUPPORTED")
        void save_callLog_returns400() throws Exception {
            var source = seedMessage(dmAliceBob, bobId, "Cuộc gọi thoại · 4:32",
                    MessageContentType.CALL);

            mvc.perform(post("/api/me/documents/saves")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody(source.getId(), "batch-call")))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("SAVE_NOT_SUPPORTED"));
        }

        @Test
        // FR-005: không lưu được tin của hội thoại mình không tham gia
        @DisplayName("Lưu tin thuộc hội thoại người khác → 404")
        void save_messageFromForeignConversation_returns404() throws Exception {
            var carolId = saveUser("carol", "Carol").getId();
            var dmBobCarol = saveDmConversation(bobId, carolId);
            var source = seedMessage(dmBobCarol, bobId, "chuyện riêng của Bob và Carol");

            mvc.perform(post("/api/me/documents/saves")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody(source.getId(), "batch-foreign")))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void save_missingToken_returns401() throws Exception {
            mvc.perform(post("/api/me/documents/saves")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(saveBody("m_khong_ton_tai", "batch-401")))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("POST/GET /api/me/documents/messages — gửi và đọc trong kho")
    class Messages {

        @Test
        // FR-012: gửi trực tiếp vào kho
        @DisplayName("Gửi text vào kho → 200 + đọc lịch sử thấy đúng nội dung")
        void sendThenRead_returnsMessage() throws Exception {
            var sent = sendToStore(aliceToken, "wifi nhà: 8 chữ số cuối CMND");
            mvc.perform(asyncDispatch(sent))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.text").value("wifi nhà: 8 chữ số cuối CMND"));

            mvc.perform(get("/api/me/documents/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].text").value("wifi nhà: 8 chữ số cuối CMND"));
        }

        @Test
        // FR-002: gửi vào kho khi chưa từng mở kho vẫn chạy
        @DisplayName("Gửi khi chưa có kho → kho được tạo tự động, không lỗi")
        void send_withoutExistingStore_createsStore() throws Exception {
            mvc.perform(asyncDispatch(sendToStore(aliceToken, "ghi chú đầu tiên")))
                    .andExpect(status().isOk());

            assertThat(conversationRepo.findAll().stream().filter(ConversationEntity::isSelf))
                    .hasSize(1);
        }

        @Test
        // FR-005: kho của ai người nấy đọc
        @DisplayName("Người khác đọc kho của mình → chỉ thấy kho của chính họ, rỗng")
        void read_otherUser_seesOwnEmptyStore() throws Exception {
            mvc.perform(asyncDispatch(sendToStore(aliceToken, "riêng tư của Alice")))
                    .andExpect(status().isOk());

            String bobToken = jwt.issue(bobId, "bob");
            mvc.perform(get("/api/me/documents/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(0));
        }

        @Test
        @DisplayName("Đánh dấu một tin trong kho → đọc lại lịch sử thấy đúng tin đó được đánh dấu")
        void read_bookmarkedMessage_returnsBookmarkFlag() throws Exception {
            // given
            String bookmarkedId = sendAndGetId("cần nhớ");
            String plainId = sendAndGetId("không đánh dấu");
            setBookmark(bookmarkedId, true);

            // when / then
            readStore()
                    .andExpect(jsonPath("$[?(@.id == '%s')].isBookmarked".formatted(bookmarkedId))
                            .value(true))
                    .andExpect(jsonPath("$[?(@.id == '%s')].isBookmarked".formatted(plainId))
                            .value(false));
        }

        @Test
        @DisplayName("Bỏ đánh dấu tin trong kho → đọc lại lịch sử không còn dấu")
        void read_unbookmarkedMessage_returnsNoBookmarkFlag() throws Exception {
            // given
            String messageId = sendAndGetId("đánh dấu rồi bỏ");
            setBookmark(messageId, true);
            setBookmark(messageId, false);

            // when / then
            readStore().andExpect(jsonPath("$[0].isBookmarked").value(false));
        }

        private String sendAndGetId(String text) throws Exception {
            var response = mvc.perform(asyncDispatch(sendToStore(aliceToken, text)))
                    .andExpect(status().isOk()).andReturn().getResponse();
            return json.readTree(response.getContentAsString()).get("id").asText();
        }

        private void setBookmark(String messageId, boolean bookmarked) throws Exception {
            mvc.perform(put("/api/chat/messages/{messageId}/bookmark", messageId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{ \"bookmarked\": %s }".formatted(bookmarked)))
                    .andExpect(status().isOk());
        }

        private ResultActions readStore() throws Exception {
            return mvc.perform(get("/api/me/documents/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Gửi mà thiếu Authorization header → 401")
        void send_missingToken_returns401() throws Exception {
            mvc.perform(post("/api/me/documents/messages")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("""
                                    { "text": "không có token" }
                                    """))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Kho không xoá được")
    class NotDeletable {

        @Test
        // FR-004: kho không cho xoá / ẩn khỏi danh sách
        @DisplayName("DELETE hội thoại kho → 400 STORE_NOT_DELETABLE")
        void deleteStore_returns400() throws Exception {
            String storeId = extractStoreId();

            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .delete("/api/conversations/" + storeId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("STORE_NOT_DELETABLE"));
        }
    }

    // --- helpers ---

    /**
     * Gửi một tin vào kho. Endpoint trả {@code Mono} nên MockMvc dừng ở bước
     * async started — caller phải {@code asyncDispatch} để lấy response thật.
     */
    private MvcResult sendToStore(String token, String text) throws Exception {
        return mvc.perform(post("/api/me/documents/messages")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{ \"text\": \"%s\" }".formatted(text)))
                .andExpect(request().asyncStarted())
                .andReturn();
    }

    private String extractStoreId() throws Exception {
        var result = mvc.perform(get("/api/me/documents")
                        .header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isOk()).andReturn();
        return json.readTree(result.getResponse().getContentAsString())
                .get("conversationId").asText();
    }

    private ConversationEntity onlySelfStore() {
        var stores = conversationRepo.findAll().stream()
                .filter(ConversationEntity::isSelf).toList();
        assertThat(stores).hasSize(1);
        return stores.get(0);
    }

    private String saveBody(String messageId, String clientBatchId) {
        return """
                { "messageIds": ["%s"], "clientBatchId": "%s" }
                """.formatted(messageId, clientBatchId);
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

    private MessageEntity seedMessage(ConversationEntity conv, String senderId, String text) {
        return seedMessage(conv, senderId, text, MessageContentType.TEXT);
    }

    private MessageEntity seedMessage(ConversationEntity conv, String senderId,
                                      String text, String contentType) {
        var message = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conv.getId(), senderId, null, contentType, text, Instant.now());
        return messageRepo.save(message);
    }
}
