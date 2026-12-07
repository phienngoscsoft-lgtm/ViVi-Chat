package com.example.chat.chat.recall;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.pin.MessagePinEventEntity;
import com.example.chat.chat.pin.MessagePinEventRepository;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.core.io.ClassPathResource;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * V76 — dọn nội dung còn sót của tin thu hồi TRƯỚC rà soát DB 2026-09-26 (khi thu hồi
 * chỉ xoá text). Chạy lại nội dung file migration trên dữ liệu kiểu cũ.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("V76 dọn nội dung sót của tin thu hồi kiểu cũ (LegacyRecalledContentWipeIT)")
class LegacyRecalledContentWipeIT {

    private static final String SECRET = "bảng lương tháng 9";

    @Autowired private MessageRepository messageRepo;
    @Autowired private MessagePinEventRepository pinEventRepo;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private ObjectMapper json;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String aliceId;
    private String bobId;
    private String dmId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "lrw");
        aliceId = users.create("alice");
        bobId = users.create("bob");
        dmId = dmProvisioning.getOrCreate(aliceId, bobId).getId();
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    @DisplayName("Tin thu hồi kiểu cũ → mất text, link, metadata nội dung; chỉ giữ tham chiếu object cho job dọn tệp")
    void legacyRecalledMessage_keepsOnlyStorageReference() throws Exception {
        // given
        String recalledId = saveFileMessage(Instant.now());

        // when
        runV76();

        // then
        var row = rowOf(recalledId);
        assertThat(row.get("text")).isNull();
        assertThat(row.get("first_url")).isNull();
        assertThat(row.get("has_url")).isEqualTo(false);
        assertThat(json.readTree((String) row.get("metadata")))
                .isEqualTo(json.readTree("""
                        {"attachment_id": "att_legacy", "attachment_object_key": "file/2026/08/luong.pdf"}
                        """));
    }

    @Test
    @DisplayName("Trích đoạn tin thu hồi kiểu cũ trong tin trả lời và lịch sử ghim → bị xoá")
    void copiesOfLegacyRecalledContent_areWiped() {
        // given
        String recalledId = saveFileMessage(Instant.now());
        String replyId = saveReplyTo(recalledId);
        String pinEventId = savePinEvent(recalledId);

        // when
        runV76();

        // then
        var reply = rowOf(replyId);
        assertThat(reply.get("reply_to_snippet")).isNull();
        assertThat(reply.get("reply_to_is_recalled")).isEqualTo(true);
        assertThat(pinEventRepo.findById(pinEventId).orElseThrow().getMessagePreview()).isEmpty();
    }

    @Test
    @DisplayName("Tin chưa thu hồi cùng các bản sao trích đoạn của nó → giữ nguyên")
    void liveMessageAndItsCopies_areUntouched() {
        // given
        String liveId = saveFileMessage(null);
        String replyId = saveReplyTo(liveId);
        String pinEventId = savePinEvent(liveId);

        // when
        runV76();

        // then
        assertThat(rowOf(liveId).get("text")).isEqualTo(SECRET);
        assertThat(rowOf(liveId).get("first_url")).isNotNull();
        assertThat(rowOf(replyId).get("reply_to_snippet")).isEqualTo(SECRET);
        assertThat(pinEventRepo.findById(pinEventId).orElseThrow().getMessagePreview()).isEqualTo(SECRET);
    }

    /** Tin tệp có link — {@code recalledAt != null} thì theo đúng dạng thu hồi kiểu cũ (chỉ gắn mốc). */
    private String saveFileMessage(Instant recalledAt) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), dmId, aliceId, null,
                MessageContentType.FILE, SECRET, Instant.now());
        message.setAttachmentId("att_legacy");
        message.setAttachmentObjectKey("file/2026/08/luong.pdf");
        message.setAttachmentName("luong-thang-9.pdf");
        message.setHasUrl(true);
        message.setFirstUrl("https://bi-mat.example");
        message.setRecalledAt(recalledAt);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private String saveReplyTo(String originalId) {
        var reply = new MessageEntity("m_" + UlidCreator.nextUlid(), dmId, bobId, null,
                MessageContentType.TEXT, "ok", Instant.now());
        reply.setReplyToMessageId(originalId);
        reply.setReplyToSnippet(SECRET);
        reply.setReplyToSenderId(aliceId);
        reply.setReplyToSenderName("Alice");
        messageRepo.jdbcSave(reply);
        return reply.getId();
    }

    private String savePinEvent(String messageId) {
        String id = "pe_" + UlidCreator.nextUlid();
        pinEventRepo.save(new MessagePinEventEntity(id, dmId, messageId, bobId, "pin", SECRET, Instant.now()));
        return id;
    }

    private Map<String, Object> rowOf(String messageId) {
        return jdbc.queryForMap("""
                select text, first_url, has_url, metadata::text as metadata,
                       reply_to_snippet, reply_to_is_recalled
                from messages where id = ?""", messageId);
    }

    private void runV76() {
        try {
            String sql = new String(
                    new ClassPathResource("db/migration/V76__wipe_legacy_recalled_content.sql")
                            .getInputStream().readAllBytes(),
                    StandardCharsets.UTF_8);
            jdbc.execute(sql);
        } catch (Exception e) {
            throw new IllegalStateException("Không chạy được SQL của V76", e);
        }
    }
}
