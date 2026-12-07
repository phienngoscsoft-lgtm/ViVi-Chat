package com.example.chat.chat.mydocuments;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.AttachmentEntity;
import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.attachment.StorageClient;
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
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 031 — IT cho màn dọn dẹp kho cá nhân.
 *
 * <p>Cover FR-018 → FR-025. Nhóm "Tệp dùng chung không bị vạ lây" là rủi ro cao
 * nhất của feature: lưu vào kho KHÔNG nhân bản file (030 INV-06), nên một đường
 * xoá cẩu thả sẽ làm mất nội dung ở hội thoại khác.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MyDocumentsCleanupIT {

    private static final long MB = 1024L * 1024L;

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AttachmentRepository attachmentRepo;
    @Autowired private MyDocumentsItemRepository itemRepo;
    @Autowired private MyDocumentsProvisioningService provisioningService;
    @Autowired private MyDocumentsItemWriter itemWriter;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private ConversationEntity dmAliceBob;
    private ConversationEntity aliceStore;

    @BeforeEach
    void setUp() {
        itemRepo.deleteAll();
        batchRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        attachmentRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice", "Alice").getId();
        bobId = saveUser("bob", "Bob").getId();
        aliceToken = jwt.issue(aliceId, "alice");
        dmAliceBob = saveDmConversation(aliceId, bobId);
        aliceStore = provisioningService.getOrCreate(aliceId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("GET /api/me/documents/items — liệt kê để dọn")
    class ListItems {

        @Test
        // FR-018: mục chiếm chỗ nhất nằm trên cùng
        @DisplayName("Mặc định → sắp theo kích thước giảm dần, mỗi mục kèm kích thước")
        void list_default_sortsBySizeDesc() throws Exception {
            seedStoreFile(MessageContentType.IMAGE, 2 * MB);
            seedStoreFile(MessageContentType.VIDEO, 30 * MB);
            seedStoreFile(MessageContentType.FILE, 9 * MB);

            mvc.perform(get("/api/me/documents/items")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(3))
                    .andExpect(jsonPath("$.items[0].sizeBytes").value(30 * MB))
                    .andExpect(jsonPath("$.items[1].sizeBytes").value(9 * MB))
                    .andExpect(jsonPath("$.items[2].sizeBytes").value(2 * MB));
        }

        @Test
        // FR-019: lọc theo loại nội dung
        @DisplayName("Lọc kind=video → chỉ trả video")
        void list_filterByKind_returnsOnlyThatKind() throws Exception {
            seedStoreFile(MessageContentType.IMAGE, 2 * MB);
            seedStoreFile(MessageContentType.VIDEO, 30 * MB);

            mvc.perform(get("/api/me/documents/items")
                            .param("kind", "video")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].kind").value("video"));
        }

        @Test
        // FR-018: phân trang không bỏ sót, không lặp
        @DisplayName("Phân trang limit=2 → trang sau nối tiếp đúng, không trùng mục")
        void list_paging_hasNoGapOrOverlap() throws Exception {
            seedStoreFile(MessageContentType.IMAGE, 5 * MB);
            seedStoreFile(MessageContentType.IMAGE, 4 * MB);
            seedStoreFile(MessageContentType.IMAGE, 3 * MB);

            var first = mvc.perform(get("/api/me/documents/items")
                            .param("limit", "2")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andReturn();
            var firstBody = json.readTree(first.getResponse().getContentAsString());
            String cursor = firstBody.get("nextCursor").asText();

            mvc.perform(get("/api/me/documents/items")
                            .param("limit", "2").param("cursor", cursor)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].sizeBytes").value(3 * MB));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void list_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/me/documents/items"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("POST /api/me/documents/items/delete — xoá hàng loạt")
    class DeleteItems {

        @Test
        // FR-022, FR-025: xoá nhiều mục một lượt, dung lượng giảm đúng
        @DisplayName("Xoá 2 trong 3 mục → biến mất khỏi kho, usedBytes giảm đúng tổng đã xoá")
        void delete_multipleItems_freesExactBytes() throws Exception {
            var keep = seedStoreFile(MessageContentType.IMAGE, 2 * MB);
            var drop1 = seedStoreFile(MessageContentType.VIDEO, 30 * MB);
            var drop2 = seedStoreFile(MessageContentType.FILE, 8 * MB);

            mvc.perform(post("/api/me/documents/items/delete")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(deleteBody(drop1.getId(), drop2.getId())))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.deletedCount").value(2))
                    .andExpect(jsonPath("$.freedBytes").value(38 * MB))
                    .andExpect(jsonPath("$.usedBytes").value(2 * MB));

            assertThat(itemRepo.findAll()).hasSize(1);
            assertThat(itemRepo.findById(keep.getId())).isPresent();
            assertThat(messageRepo.jdbcFindAllById(List.of(drop1.getId(), drop2.getId())))
                    .as("tin nhắn bị xoá cứng, không phải soft-delete")
                    .isEmpty();
        }

        @Test
        // FR-022: bấm hai lần hoặc hai thiết bị cùng xoá không được báo lỗi
        @DisplayName("Xoá lại id đã xoá → 200 với deletedCount = 0, không lỗi")
        void delete_alreadyDeleted_isIdempotent() throws Exception {
            var item = seedStoreFile(MessageContentType.IMAGE, MB);

            mvc.perform(post("/api/me/documents/items/delete")
                    .header("Authorization", "Bearer " + aliceToken)
                    .contentType(MediaType.APPLICATION_JSON)
                    .content(deleteBody(item.getId()))).andExpect(status().isOk());

            mvc.perform(post("/api/me/documents/items/delete")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(deleteBody(item.getId())))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.deletedCount").value(0));
        }

        @Test
        // FR-023: kho của ai người nấy dọn
        @DisplayName("Xoá mục thuộc kho người khác → 403, mục vẫn còn")
        void delete_foreignItem_returns403() throws Exception {
            var bobStore = provisioningService.getOrCreate(bobId);
            var bobItem = seedStoreFile(bobStore, bobId, MessageContentType.IMAGE, 3 * MB);

            mvc.perform(post("/api/me/documents/items/delete")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(deleteBody(bobItem.getId())))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_STORE_OWNER"));

            assertThat(itemRepo.findById(bobItem.getId()))
                    .as("mục của Bob còn nguyên").isPresent();
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void delete_missingToken_returns401() throws Exception {
            mvc.perform(post("/api/me/documents/items/delete")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(deleteBody("m_khong_ton_tai")))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Tệp dùng chung không bị vạ lây")
    class SharedAttachment {

        @Test
        // FR-015, FR-024, SC-006: xoá trong kho không được đụng tin ở hội thoại khác
        @DisplayName("Xoá mục trong kho khi tin gốc ở DM còn → object GIỮ NGUYÊN, tin DM còn nguyên")
        void delete_sharedWithDm_keepsObjectAndSourceMessage() throws Exception {
            var attachment = saveAttachment(6 * MB);
            var dmMessage = seedMessage(dmAliceBob, bobId, MessageContentType.IMAGE, attachment);
            var storeCopy = seedStoreFile(aliceStore, aliceId, MessageContentType.IMAGE, attachment);

            mvc.perform(post("/api/me/documents/items/delete")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(deleteBody(storeCopy.getId())))
                    .andExpect(status().isOk());

            verify(storageClient, never()).delete(anyString());
            assertThat(attachmentRepo.findById(attachment.getId()).orElseThrow().getStatus())
                    .as("attachment không bị đánh dấu DELETED")
                    .isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(messageRepo.jdbcFindAllById(List.of(dmMessage.getId())))
                    .as("tin nhắn ở DM còn nguyên").hasSize(1);
        }

        @Test
        // FR-024: chỉ khi hết tham chiếu thì file mới thật sự bị xoá
        @DisplayName("Mục trong kho là tin CUỐI tham chiếu → object bị xoá khỏi storage")
        void delete_lastReference_deletesObject() throws Exception {
            var attachment = saveAttachment(6 * MB);
            var storeCopy = seedStoreFile(aliceStore, aliceId, MessageContentType.IMAGE, attachment);

            mvc.perform(post("/api/me/documents/items/delete")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(deleteBody(storeCopy.getId())))
                    .andExpect(status().isOk());

            verify(storageClient, times(1)).delete(attachment.getObjectKey());
            assertThat(attachmentRepo.findById(attachment.getId()).orElseThrow().getStatus())
                    .isEqualTo(AttachmentEntity.Status.DELETED);
        }
    }

    // --- helpers ---

    private MessageEntity seedStoreFile(String contentType, long sizeBytes) {
        return seedStoreFile(aliceStore, aliceId, contentType, sizeBytes);
    }

    private MessageEntity seedStoreFile(ConversationEntity store, String ownerId,
                                        String contentType, long sizeBytes) {
        return seedStoreFile(store, ownerId, contentType, saveAttachment(sizeBytes));
    }

    private MessageEntity seedStoreFile(ConversationEntity store, String ownerId,
                                        String contentType, AttachmentEntity attachment) {
        var message = seedMessage(store, ownerId, contentType, attachment);
        itemWriter.record(message, ownerId);
        return message;
    }

    private MessageEntity seedMessage(ConversationEntity conv, String senderId,
                                      String contentType, AttachmentEntity attachment) {
        var message = new MessageEntity(newId("m"), conv.getId(), senderId, null,
                contentType, null, Instant.now());
        message.setAttachmentId(attachment.getId());
        return messageRepo.save(message);
    }

    private AttachmentEntity saveAttachment(long sizeBytes) {
        var attachment = new AttachmentEntity(newId("att"), aliceId,
                "img/2026/08/" + UUID.randomUUID() + ".bin", "image/png", sizeBytes,
                "file.bin", null, null, null, true, Instant.now());
        attachment.setStatus(AttachmentEntity.Status.ATTACHED);
        return attachmentRepo.save(attachment);
    }

    private String deleteBody(String... messageIds) {
        String ids = String.join("\", \"", messageIds);
        return "{ \"messageIds\": [\"" + ids + "\"] }";
    }

    private UserEntity saveUser(String username, String displayName) {
        return userJpa.save(new UserEntity(newId("u"), username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private ConversationEntity saveDmConversation(String a, String b) {
        var sorted = a.compareTo(b) <= 0 ? a + "_" + b : b + "_" + a;
        var conv = new ConversationEntity(newId("c"), "dm", sorted, null, a, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), a, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), b, "member", Instant.now()));
        return conv;
    }

    private static String newId(String prefix) {
        return prefix + "_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16);
    }
}
