package com.example.chat.chat.attachment;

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
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 016 (US2 — FR-012/SC-006) — IT backfill V41: tin nhắn cũ lưu URL
 * công khai phải được chuyển sang cơ chế attachment_id + link ký, tự động,
 * idempotent.
 *
 * <p>Flyway đã chạy V41 lúc khởi động context (no-op trên DB test rỗng); test
 * seed dữ liệu kiểu cũ rồi CHẠY LẠI nội dung file SQL — vừa verify logic
 * backfill vừa verify tính idempotent.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AttachmentBackfillIT {

    private static final String LEGACY_BASE = "http://localhost:9000/chat-attachments-test/";

    @Autowired private MockMvc mvc;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AttachmentRepository attachmentRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private String aliceId;
    private String bobId;
    private String bobToken;
    private String convId;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        attachmentRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice");
        var bob = saveUser("bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        bobToken = jwt.issue(bobId, "bob");

        // DM conversation kiểu cũ giữa alice–bob.
        String dmKey = aliceId.compareTo(bobId) <= 0
                ? aliceId + "_" + bobId : bobId + "_" + aliceId;
        convId = "conv_" + UUID.randomUUID().toString().substring(0, 8);
        conversationRepo.save(new ConversationEntity(
                convId, "dm", dmKey, null, aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(convId, aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(convId, bobId, "member", Instant.now()));

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        when(storageClient.presignGet(anyString(), any()))
                .thenAnswer(inv -> LEGACY_BASE + inv.getArgument(0) + "?X-Amz-Signature=test-sig");
    }

    @Nested
    @DisplayName("Backfill V41 trên dữ liệu kiểu cũ")
    class Backfill {

        @Test
        @DisplayName("Tin cũ có attachment_url → tạo row ATTACHED + metadata gắn id/object_key (FR-012)")
        void legacyMessage_getsBackfilled() throws Exception {
            String url = LEGACY_BASE + "img/2026/01/legacy-photo.png";
            seedLegacyMessage("m_legacy1", url, "image/png", "legacy-photo.png");

            runBackfillSql();

            // Row attachments tạo đúng object_key + trạng thái.
            var row = attachmentRepo.findByObjectKey("img/2026/01/legacy-photo.png").orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(row.isVerified()).isTrue();
            assertThat(row.getUploaderId()).isEqualTo(aliceId);

            // Metadata message được gắn attachment_id — không còn message mồ côi.
            Integer unmatched = jdbc.queryForObject("""
                    SELECT count(*) FROM messages
                    WHERE metadata->>'attachment_url' IS NOT NULL
                      AND metadata->>'attachment_id' IS NULL
                    """, Integer.class);
            assertThat(unmatched).as("mọi message cũ phải match được row attachments").isZero();

            // History trả payload với link ký tươi (SC-006).
            mvc.perform(get("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].attachment.id").value(row.getId()))
                    .andExpect(jsonPath("$.items[0].attachment.url")
                            .value(org.hamcrest.Matchers.containsString("X-Amz-Signature")));
        }

        @Test
        @DisplayName("2 tin (forward) cùng attachment_url → chia sẻ CÙNG một attachment row")
        void forwardedMessages_shareOneAttachmentRow() {
            String url = LEGACY_BASE + "file/2026/02/report.pdf";
            seedLegacyMessage("m_src", url, "application/pdf", "report.pdf");
            seedLegacyMessage("m_fwd", url, "application/pdf", "report.pdf");

            runBackfillSql();

            var ids = jdbc.queryForList("""
                    SELECT DISTINCT metadata->>'attachment_id' FROM messages
                    WHERE metadata->>'attachment_url' IS NOT NULL
                    """, String.class);
            assertThat(ids).as("cả 2 message trỏ cùng 1 attachment").hasSize(1);
            assertThat(attachmentRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Chạy backfill lần 2 → idempotent, không tạo thêm row / không đổi id")
        void rerun_isIdempotent() {
            String url = LEGACY_BASE + "img/2026/03/photo.jpg";
            seedLegacyMessage("m_x", url, "image/jpeg", "photo.jpg");

            runBackfillSql();
            String firstId = jdbc.queryForObject(
                    "SELECT metadata->>'attachment_id' FROM messages WHERE id = 'm_x'",
                    String.class);
            runBackfillSql();

            assertThat(attachmentRepo.count()).isEqualTo(1);
            String secondId = jdbc.queryForObject(
                    "SELECT metadata->>'attachment_id' FROM messages WHERE id = 'm_x'",
                    String.class);
            assertThat(secondId).isEqualTo(firstId);
        }

        @Test
        @DisplayName("URL không khớp pattern base-url → vẫn tạo row (object_key = URL gốc), không crash")
        void unmatchableUrl_doesNotCrash() {
            // URL không có scheme — regexp không strip được prefix.
            seedLegacyMessage("m_weird", "weird-path/no-scheme.bin",
                    "application/octet-stream", "no-scheme.bin");

            runBackfillSql();

            // Không crash; message vẫn được gắn id (object_key = nguyên chuỗi).
            String attachedId = jdbc.queryForObject(
                    "SELECT metadata->>'attachment_id' FROM messages WHERE id = 'm_weird'",
                    String.class);
            assertThat(attachedId).isNotBlank();
        }
    }

    // --- helpers ---

    private UserEntity saveUser(String username) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                username, Instant.now()));
    }

    /** Seed tin nhắn KIỂU CŨ: metadata chỉ có attachment_url + metadata render. */
    private void seedLegacyMessage(String id, String url, String mime, String name) {
        var msg = new MessageEntity(id, convId, aliceId, null,
                mime.startsWith("image/") ? "image" : "file", null, Instant.now());
        msg.setAttachmentUrl(url);
        msg.setAttachmentMime(mime);
        msg.setAttachmentSize(1234L);
        msg.setAttachmentName(name);
        messageRepo.jdbcSave(msg);
    }

    /** Chạy lại nội dung file V41 (idempotent theo thiết kế). */
    private void runBackfillSql() {
        try {
            String sql = new String(
                    new ClassPathResource("db/migration/V41__backfill_attachments.sql")
                            .getInputStream().readAllBytes(),
                    StandardCharsets.UTF_8);
            jdbc.execute(sql);
        } catch (Exception e) {
            throw new IllegalStateException("Không chạy được SQL backfill V41", e);
        }
    }
}
