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
import com.example.chat.config.AppProperties;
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
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 031 — IT cho nội dung lưu tạm khi kho vượt hạn mức.
 *
 * <p>Hạn mức hạ xuống 1MB CHỈ trong lớp test này để chạm trần bằng vài tệp nhỏ
 * thay vì phải nạp đủ 100MB — hạ ở hồ sơ test chung sẽ làm đỏ các IT khác vốn
 * giả định kho còn rộng.
 *
 * <p>Cover FR-009 → FR-016.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = "app.my-documents.quota-mb=1")
class MyDocumentsTemporaryIT {

    private static final long KB = 1024L;

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AttachmentRepository attachmentRepo;
    @Autowired private MyDocumentsItemRepository itemRepo;
    @Autowired private MyDocumentsProvisioningService provisioningService;
    @Autowired private MyDocumentsItemWriter itemWriter;
    @Autowired private MyDocumentsExpiryJob expiryJob;
    @Autowired private AppProperties props;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private ConversationEntity aliceStore;
    private ConversationEntity dmAliceBob;
    private long quotaBytes;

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
        aliceStore = provisioningService.getOrCreate(aliceId);
        dmAliceBob = saveDmConversation(aliceId, bobId);
        quotaBytes = props.myDocuments().quotaBytes();

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("Phân loại diện lưu trữ khi lưu")
    class Classify {

        @Test
        // FR-009: kho chưa vượt trần thì nội dung mới là dài hạn
        @DisplayName("Kho còn chỗ → mục mới là PERMANENT, không có mốc hết hạn")
        void classify_underQuota_isPermanent() {
            var item = itemOf(seedStoreFile(MessageContentType.IMAGE, 10 * KB));

            assertThat(item.getStorageClass())
                    .isEqualTo(MyDocumentsItemEntity.StorageClass.PERMANENT);
            assertThat(item.getExpiresAt()).isNull();
        }

        @Test
        // FR-010, FR-011: vượt trần vẫn lưu được, nhưng là lưu tạm có hạn
        @DisplayName("Kho đã vượt trần → mục mới vẫn lưu thành công, là TEMPORARY với hạn đúng TTL")
        void classify_overQuota_isTemporaryWithTtl() {
            fillPastQuota();

            var item = itemOf(seedStoreFile(MessageContentType.FILE, 10 * KB));

            assertThat(item.getStorageClass())
                    .as("lưu vẫn thành công, chỉ đổi diện lưu trữ")
                    .isEqualTo(MyDocumentsItemEntity.StorageClass.TEMPORARY);
            assertThat(item.getExpiresAt()).isNotNull();
            long days = ChronoUnit.DAYS.between(item.getCreatedAt(), item.getExpiresAt());
            assertThat(days).isEqualTo(props.myDocuments().temporaryTtlDays());
        }

        @Test
        // FR-003: nội dung lưu tạm không tính vào dung lượng đã dùng
        @DisplayName("Lưu tạm không làm tăng usedBytes, nhưng hiện trong tóm tắt lưu tạm")
        void classify_temporaryItem_doesNotCountToUsage() throws Exception {
            fillPastQuota();
            long usedBefore = itemRepo.sumPermanentBytes(aliceId);

            seedStoreFile(MessageContentType.FILE, 300 * KB);

            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.usedBytes").value(usedBefore))
                    .andExpect(jsonPath("$.state").value("OVER_QUOTA"))
                    .andExpect(jsonPath("$.temporary.count").value(1))
                    .andExpect(jsonPath("$.temporary.bytes").value(300 * KB))
                    .andExpect(jsonPath("$.temporary.nextExpiryAt").isNotEmpty());
        }
    }

    @Nested
    @DisplayName("POST /api/me/documents/items/{id}/keep — giữ dài hạn")
    class Keep {

        @Test
        // FR-013: dọn bớt rồi thì giữ lại được
        @DisplayName("Còn đủ chỗ → chuyển sang PERMANENT, mất mốc hết hạn, usedBytes tăng")
        void keep_withRoom_becomesPermanent() throws Exception {
            var temporary = seedTemporaryItem(200 * KB);

            mvc.perform(post("/api/me/documents/items/" + temporary.getMessageId() + "/keep")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.storageClass").value("PERMANENT"))
                    .andExpect(jsonPath("$.usedBytes").value(200 * KB));

            var reloaded = itemRepo.findById(temporary.getMessageId()).orElseThrow();
            assertThat(reloaded.getExpiresAt()).isNull();
        }

        @Test
        // FR-013: không đủ chỗ thì từ chối kèm lý do rõ ràng
        @DisplayName("Kho không còn chỗ → 409 QUOTA_EXCEEDED, mục vẫn là TEMPORARY")
        void keep_withoutRoom_returns409() throws Exception {
            fillPastQuota();
            var temporary = seedTemporaryItem(50 * KB);

            mvc.perform(post("/api/me/documents/items/" + temporary.getMessageId() + "/keep")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("QUOTA_EXCEEDED"));

            assertThat(itemRepo.findById(temporary.getMessageId()).orElseThrow().isTemporary())
                    .isTrue();
        }

        @Test
        // FR-013: bấm lại trên thiết bị thứ hai không phải là sai
        @DisplayName("Mục đã dài hạn → 200 idempotent, không đổi gì")
        void keep_alreadyPermanent_isIdempotent() throws Exception {
            var permanent = itemOf(seedStoreFile(MessageContentType.IMAGE, 10 * KB));

            mvc.perform(post("/api/me/documents/items/" + permanent.getMessageId() + "/keep")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.storageClass").value("PERMANENT"));
        }

        @Test
        @DisplayName("Mục không tồn tại → 404")
        void keep_unknownItem_returns404() throws Exception {
            mvc.perform(post("/api/me/documents/items/m_khong_ton_tai/keep")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("Dọn nội dung hết hạn")
    class Expiry {

        @Test
        // FR-014: quá hạn thì bị xoá và dung lượng được giải phóng
        @DisplayName("Mục quá hạn → bị xoá khỏi kho; mục chưa tới hạn → còn nguyên")
        void expiryJob_removesOnlyExpired() {
            var expired = seedTemporaryItem(100 * KB, Instant.now().minus(1, ChronoUnit.DAYS));
            var notYet = seedTemporaryItem(100 * KB, Instant.now().plus(5, ChronoUnit.DAYS));

            expiryJob.cleanup();

            assertThat(itemRepo.findById(expired.getMessageId()))
                    .as("mục quá hạn bị dọn").isEmpty();
            assertThat(itemRepo.findById(notYet.getMessageId()))
                    .as("mục chưa tới hạn còn nguyên").isPresent();
        }

        @Test
        // FR-015: dọn hết hạn không được đụng nội dung ngoài kho
        @DisplayName("Mục hết hạn dùng chung tệp với tin ở DM → tin DM vẫn còn, object không bị xoá")
        void expiryJob_sharedAttachment_keepsSourceMessage() {
            var attachment = saveAttachment(100 * KB);
            var dmMessage = seedMessage(dmAliceBob, bobId, MessageContentType.IMAGE, attachment);
            var expired = seedTemporaryItem(attachment, Instant.now().minus(1, ChronoUnit.DAYS));

            expiryJob.cleanup();

            assertThat(itemRepo.findById(expired.getMessageId())).isEmpty();
            assertThat(messageRepo.jdbcFindAllById(List.of(dmMessage.getId())))
                    .as("tin nhắn ở DM không bị vạ lây").hasSize(1);
            assertThat(attachmentRepo.findById(attachment.getId()).orElseThrow().getStatus())
                    .isEqualTo(AttachmentEntity.Status.ATTACHED);
        }

        @Test
        // Rà soát DB 2026-09-26: xoá dòng mục trước rồi mới dọn storage thì storage lỗi
        // để lại tin không còn mục nào trỏ tới — không lượt dọn nào tìm lại được nó
        @DisplayName("Storage lỗi khi dọn mục hết hạn → mục, tin và tệp còn nguyên để lần sau thử lại")
        void expiryJob_storageFails_keepsItemForRetry() {
            // given
            var expired = seedTemporaryItem(100 * KB, Instant.now().minus(1, ChronoUnit.DAYS));
            doThrow(new RuntimeException("MinIO down")).when(storageClient).delete(anyString());

            // when
            expiryJob.cleanup();

            // then
            assertThat(itemRepo.findById(expired.getMessageId())).as("mục còn để thử lại").isPresent();
            assertThat(messageRepo.jdbcFindAllById(List.of(expired.getMessageId())))
                    .as("tin trong kho chưa bị xoá").hasSize(1);
            assertThat(attachmentRepo.findById(expired.getAttachmentId()).orElseThrow().getStatus())
                    .isEqualTo(AttachmentEntity.Status.ATTACHED);
        }
    }

    @Nested
    @DisplayName("Đổi hạn mức không phá dữ liệu")
    class QuotaChange {

        @Test
        // FR-016: hạ hạn mức chỉ đổi trạng thái, không đổi diện và không xoá gì
        @DisplayName("Kho vượt trần sau khi hạ hạn mức → không mục nào đổi diện hay bị xoá")
        void lowerQuota_doesNotTouchExistingItems() throws Exception {
            // Hạn mức test là 1MB; nạp 900KB rồi coi như hạ trần bằng cách nạp thêm
            // cho vượt — mọi mục cũ phải giữ nguyên diện PERMANENT.
            var first = itemOf(seedStoreFile(MessageContentType.IMAGE, 600 * KB));
            var second = itemOf(seedStoreFile(MessageContentType.IMAGE, 600 * KB));

            assertThat(itemRepo.sumPermanentBytes(aliceId)).isGreaterThan(quotaBytes);

            mvc.perform(get("/api/me/documents/storage")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.state").value("OVER_QUOTA"));

            assertThat(itemRepo.findById(first.getMessageId()).orElseThrow().getStorageClass())
                    .isEqualTo(MyDocumentsItemEntity.StorageClass.PERMANENT);
            assertThat(itemRepo.findById(second.getMessageId()).orElseThrow().getStorageClass())
                    .as("mục lưu khi kho chưa đầy vẫn là dài hạn dù giờ đã vượt trần")
                    .isEqualTo(MyDocumentsItemEntity.StorageClass.PERMANENT);
        }
    }

    // --- helpers ---

    /** Nạp cho tới khi kho vượt trần, dùng đúng đường ghi thật. */
    private void fillPastQuota() {
        long remaining = quotaBytes;
        while (remaining > 0) {
            long chunk = Math.min(remaining, 400 * KB);
            seedStoreFile(MessageContentType.IMAGE, chunk);
            remaining -= chunk;
        }
        assertThat(itemRepo.sumPermanentBytes(aliceId))
                .as("kho phải đã chạm trần trước khi test tiếp")
                .isGreaterThanOrEqualTo(quotaBytes);
    }

    private MyDocumentsItemEntity seedTemporaryItem(long sizeBytes) {
        return seedTemporaryItem(saveAttachment(sizeBytes), Instant.now().plus(30, ChronoUnit.DAYS));
    }

    private MyDocumentsItemEntity seedTemporaryItem(long sizeBytes, Instant expiresAt) {
        return seedTemporaryItem(saveAttachment(sizeBytes), expiresAt);
    }

    private MyDocumentsItemEntity seedTemporaryItem(AttachmentEntity attachment, Instant expiresAt) {
        var message = seedMessage(aliceStore, aliceId, MessageContentType.FILE, attachment);
        return itemRepo.save(new MyDocumentsItemEntity(
                message.getId(), aliceId, aliceStore.getId(), attachment.getId(),
                attachment.getSizeBytes(), MyDocumentsItemEntity.Kind.FILE,
                MyDocumentsItemEntity.StorageClass.TEMPORARY, expiresAt, Instant.now()));
    }

    private MessageEntity seedStoreFile(String contentType, long sizeBytes) {
        var message = seedMessage(aliceStore, aliceId, contentType, saveAttachment(sizeBytes));
        itemWriter.record(message, aliceId);
        return message;
    }

    private MyDocumentsItemEntity itemOf(MessageEntity message) {
        return itemRepo.findById(message.getId()).orElseThrow();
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
