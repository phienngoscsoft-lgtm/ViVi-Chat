package com.example.chat.chat.mydocuments;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.AttachmentEntity;
import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.forward.MessageForwardBatchRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.config.AppProperties;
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
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 031 — IT cho dung lượng kho cá nhân.
 *
 * <p>Cover FR-001 → FR-006: mức đã dùng khớp tổng thật, mỗi tệp tính đúng một
 * lần, nội dung ngoài kho và tin văn bản không tính.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MyDocumentsStorageIT {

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
    @Autowired private AppProperties props;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private ConversationEntity dmAliceBob;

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

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("GET /api/me/documents/storage — mức đã dùng")
    class Usage {

        @Test
        // FR-006: người dùng thấy hạn mức đang áp dụng ngay cả khi kho trống
        @DisplayName("Kho trống → đã dùng 0 byte, trả kèm hạn mức và trạng thái OK")
        void storage_emptyStore_returnsZeroUsed() throws Exception {
            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(0))
                    .andExpect(jsonPath("$.quotaBytes").value(props.myDocuments().quotaBytes()))
                    .andExpect(jsonPath("$.warnPercent").value(props.myDocuments().warnPercent()))
                    .andExpect(jsonPath("$.state").value("OK"))
                    .andExpect(jsonPath("$.temporary.count").value(0));
        }

        @Test
        // FR-001, FR-005: tổng khớp kích thước thật và phân rã cộng lại bằng tổng
        @DisplayName("3 ảnh + 1 tệp trong kho → tổng khớp và phân rã cộng lại bằng tổng")
        void storage_mixedContent_sumMatchesBreakdown() throws Exception {
            var store = provisioningService.getOrCreate(aliceId);
            seedStoreFile(store, MessageContentType.IMAGE, 2 * MB);
            seedStoreFile(store, MessageContentType.IMAGE, 3 * MB);
            seedStoreFile(store, MessageContentType.IMAGE, 5 * MB);
            seedStoreFile(store, MessageContentType.FILE, 10 * MB);

            var result = mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(20 * MB))
                    .andReturn();

            var breakdown = json.readTree(result.getResponse().getContentAsString()).get("breakdown");
            long sum = 0;
            for (var entry : breakdown) {
                sum += entry.get("bytes").asLong();
            }
            assertThat(sum).as("tổng các nhóm phải bằng đúng usedBytes").isEqualTo(20 * MB);
        }

        @Test
        // FR-001: văn bản và liên kết không chiếm dung lượng đáng kể nên không tính
        @DisplayName("Thêm tin văn bản vào kho → dung lượng không đổi")
        void storage_textMessage_doesNotCount() throws Exception {
            var store = provisioningService.getOrCreate(aliceId);
            seedStoreFile(store, MessageContentType.IMAGE, 4 * MB);
            seedStoreMessage(store, MessageContentType.TEXT, "ghi chú không có tệp");

            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(4 * MB));
        }

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void storage_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/me/documents/storage"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Không tính trùng và không tính nội dung ngoài kho")
    class CountingRules {

        @Test
        // FR-002: cùng một tệp lưu hai lần chỉ tốn dung lượng một lần
        @DisplayName("Lưu cùng một tệp hai lần → kho có 2 mục nhưng usedBytes không đổi")
        void storage_sameFileSavedTwice_countsOnce() throws Exception {
            var store = provisioningService.getOrCreate(aliceId);
            var attachment = saveAttachment(7 * MB);
            seedStoreFile(store, MessageContentType.IMAGE, attachment);
            seedStoreFile(store, MessageContentType.IMAGE, attachment);

            assertThat(itemRepo.findAll()).as("hai mục riêng biệt trong kho").hasSize(2);
            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(7 * MB));
        }

        @Test
        // FR-004: tệp trong hội thoại 1-1 không tính vào hạn mức của kho
        @DisplayName("Gửi tệp vào DM (không lưu vào kho) → dung lượng kho không đổi")
        void storage_fileInDm_doesNotCount() throws Exception {
            var attachment = saveAttachment(50 * MB);
            var message = new MessageEntity(newId("m"), dmAliceBob.getId(), aliceId, null,
                    MessageContentType.IMAGE, null, Instant.now());
            message.setAttachmentId(attachment.getId());
            messageRepo.save(message);

            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(0));
        }

        @Test
        // FR-005: mỗi tài khoản có hạn mức riêng, không nhìn thấy nhau
        @DisplayName("Kho của Bob có nội dung → dung lượng kho Alice vẫn 0")
        void storage_otherUsersStore_isolated() throws Exception {
            var bobStore = provisioningService.getOrCreate(bobId);
            seedStoreFile(bobStore, MessageContentType.VIDEO, 30 * MB, bobId);

            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(0));
        }
    }

    // --- helpers ---

    private MessageEntity seedStoreFile(ConversationEntity store, String contentType, long sizeBytes) {
        return seedStoreFile(store, contentType, sizeBytes, aliceId);
    }

    private MessageEntity seedStoreFile(ConversationEntity store, String contentType,
                                        long sizeBytes, String ownerId) {
        return seedStoreFile(store, contentType, saveAttachment(sizeBytes), ownerId);
    }

    private MessageEntity seedStoreFile(ConversationEntity store, String contentType,
                                        AttachmentEntity attachment) {
        return seedStoreFile(store, contentType, attachment, aliceId);
    }

    /** Đi qua đúng {@link MyDocumentsItemWriter} để test bám đường ghi thật. */
    private MessageEntity seedStoreFile(ConversationEntity store, String contentType,
                                        AttachmentEntity attachment, String ownerId) {
        var message = new MessageEntity(newId("m"), store.getId(), ownerId, null,
                contentType, null, Instant.now());
        message.setAttachmentId(attachment.getId());
        messageRepo.save(message);
        itemWriter.record(message, ownerId);
        return message;
    }

    private MessageEntity seedStoreMessage(ConversationEntity store, String contentType, String text) {
        var message = new MessageEntity(newId("m"), store.getId(), aliceId, null,
                contentType, text, Instant.now());
        messageRepo.save(message);
        itemWriter.record(message, aliceId);
        return message;
    }

    private AttachmentEntity saveAttachment(long sizeBytes) {
        var attachment = new AttachmentEntity(newId("att"), aliceId,
                "img/2026/08/" + UUID.randomUUID() + ".bin", "image/png", sizeBytes,
                "file.bin", null, null, null, true, Instant.now());
        attachment.setStatus(AttachmentEntity.Status.ATTACHED);
        return attachmentRepo.save(attachment);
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
