package com.example.chat.chat.message;

import com.example.chat.audit.AuditRecorder;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.AttachmentReferenceCleaner;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/** Feature 044 — chính sách lưu giữ chạy thật trên bảng {@code messages} có partition. */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Chính sách lưu giữ tin nhắn (MessageRetentionJobIT)")
class MessageRetentionJobIT {

    private static final int RETENTION_DAYS = 30;

    @Autowired private MessageRepository messageRepo;
    @Autowired private MessagePurgeService purgeService;
    @Autowired private AttachmentReferenceCleaner attachmentCleaner;
    @Autowired private AuditRecorder auditRecorder;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String senderId;
    private String conversationId;
    private final Instant now = Instant.now().truncatedTo(ChronoUnit.SECONDS);

    @BeforeEach
    void setUp() {
        jdbc.update("DELETE FROM audit_events WHERE action = 'MESSAGES_EXPIRED'");
        users = new TaggedTestUsers(userJpa, jdbc, "mret");
        senderId = users.create("sender");
        conversationId = dmProvisioning.getOrCreate(senderId, users.create("peer")).getId();
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    @DisplayName("Tin cũ hơn hạn giữ (kể cả tin còn sống, đã thu hồi) bị xoá vĩnh viễn; tin mới hơn còn nguyên; có nhật ký")
    void retention_deletesOnlyExpiredMessagesAndAudits() {
        // given
        Instant expired = now.minus(RETENTION_DAYS + 10, ChronoUnit.DAYS);
        List<String> expiredIds = List.of(
                saveMessage(expired, null),
                saveMessage(expired.plusSeconds(1), now.minus(RETENTION_DAYS + 5, ChronoUnit.DAYS)),
                saveMessage(expired.plusSeconds(2), null));
        String recentId = saveMessage(now.minus(RETENTION_DAYS - 5, ChronoUnit.DAYS), null);

        // when
        newJob(new MessageRetentionProperties(RETENTION_DAYS, 2, 1000)).deleteExpiredMessages();

        // then
        assertThat(remainingOf(expiredIds)).as("mọi tin quá hạn bị xoá, qua nhiều lô").isEmpty();
        assertThat(remainingOf(List.of(recentId))).containsExactly(recentId);
        assertThat(jdbc.queryForObject(
                "SELECT detail FROM audit_events WHERE action = 'MESSAGES_EXPIRED'", String.class))
                .isEqualTo("Đã xoá 3 tin nhắn cũ hơn 30 ngày");
    }

    @Test
    @DisplayName("Giữ vĩnh viễn (days = 0) → không xoá gì")
    void retention_disabled_deletesNothing() {
        String ancientId = saveMessage(now.minus(400, ChronoUnit.DAYS), null);

        newJob(new MessageRetentionProperties(0, 500, 1000)).deleteExpiredMessages();

        assertThat(remainingOf(List.of(ancientId))).containsExactly(ancientId);
    }

    @Test
    @DisplayName("Vượt trần mỗi đêm → chỉ xoá đúng trần, phần còn lại để đêm sau")
    void retention_respectsMaxPerRun() {
        Instant expired = now.minus(RETENTION_DAYS + 10, ChronoUnit.DAYS);
        List<String> expiredIds = List.of(
                saveMessage(expired, null),
                saveMessage(expired.plusSeconds(1), null),
                saveMessage(expired.plusSeconds(2), null));

        newJob(new MessageRetentionProperties(RETENTION_DAYS, 2, 2)).deleteExpiredMessages();

        assertThat(remainingOf(expiredIds)).hasSize(1);
    }

    @Test
    @DisplayName("Cấu hình dưới 30 ngày → nâng lên 30 để lỗi gõ không xoá sạch lịch sử")
    void properties_belowFloor_raisedTo30() {
        assertThat(new MessageRetentionProperties(1, 0, 0).days()).isEqualTo(MessageRetentionProperties.MIN_DAYS);
        assertThat(new MessageRetentionProperties(0, 0, 0).enabled()).isFalse();
    }

    private MessageRetentionJob newJob(MessageRetentionProperties props) {
        return new MessageRetentionJob(messageRepo, purgeService, attachmentCleaner, auditRecorder, props,
                Clock.fixed(now, ZoneOffset.UTC));
    }

    private String saveMessage(Instant createdAt, Instant recalledAt) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), conversationId, senderId, null,
                MessageContentType.TEXT, "tin thử lưu giữ", createdAt);
        message.setRecalledAt(recalledAt);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private List<String> remainingOf(List<String> messageIds) {
        return jdbc.queryForList("select id from messages where id = any(?)", String.class,
                (Object) messageIds.toArray(String[]::new));
    }
}
