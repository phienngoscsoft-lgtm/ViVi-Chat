package com.example.chat.chat.message;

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
import org.springframework.data.domain.Limit;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Job dọn tin chạy thật trên bảng {@code messages} có partition. Rà soát DB 2026-09-26:
 * job từng nạp MỌI tin quá hạn vào RAM trong một truy vấn; giờ đi theo lô bằng con
 * trỏ {@code (created_at, id)} — test này giữ cho câu truy vấn lô đúng trên DB thật.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Job dọn tin nhắn quá hạn theo lô (MessageGcJobIT)")
class MessageGcJobIT {

    private static final Duration GRACE_PERIOD = Duration.ofDays(30);
    private static final int TWO_PER_BATCH = 2;

    @Autowired private MessageRepository messageRepo;
    @Autowired private MessagePurgeService purgeService;
    @Autowired private AttachmentReferenceCleaner attachmentCleaner;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String senderId;
    private String conversationId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "mgc");
        senderId = users.create("sender");
        conversationId = dmProvisioning.getOrCreate(senderId, users.create("peer")).getId();
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    @DisplayName("Số tin quá hạn nhiều hơn một lô → xử lý hết qua nhiều lô; tin còn sống và tin chưa quá hạn được giữ")
    void cleanup_moreExpiredThanOneBatch_handlesAllAcrossBatches() {
        // given — 5 tin quá hạn (3 xoá mềm, 2 thu hồi còn tham chiếu tệp) cùng một mốc tạo
        // để thử cả vế so id của con trỏ, 1 tin còn sống, 1 tin mới xoá chưa quá hạn
        Instant longAgo = Instant.now().minus(40, ChronoUnit.DAYS).truncatedTo(ChronoUnit.SECONDS);
        Instant expiredAt = Instant.now().minus(35, ChronoUnit.DAYS);
        List<String> expiredDeletedIds = List.of(
                saveMessage(longAgo, expiredAt, null),
                saveMessage(longAgo, expiredAt, null),
                saveMessage(longAgo, expiredAt, null));
        List<String> expiredRecalledIds = List.of(
                saveRecalledFileMessage(longAgo.plusSeconds(1), expiredAt),
                saveRecalledFileMessage(longAgo.plusSeconds(2), expiredAt));
        String liveId = saveMessage(longAgo, null, null);
        String recentlyDeletedId = saveMessage(longAgo, Instant.now().minus(1, ChronoUnit.DAYS), null);

        // when
        newJob().cleanup();

        // then
        assertThat(remainingOf(expiredDeletedIds)).as("tin xoá mềm quá hạn bị xoá cứng, không sót ở ranh giới lô").isEmpty();
        assertThat(remainingOf(expiredRecalledIds)).as("tin thu hồi quá hạn cũng được xử lý hết qua các lô")
                .containsExactlyInAnyOrderElementsOf(expiredRecalledIds);
        assertThat(metadataOf(expiredRecalledIds)).as("đã bỏ tham chiếu tệp").containsOnlyNulls();
        assertThat(remainingOf(List.of(liveId, recentlyDeletedId)))
                .as("tin còn sống và tin chưa hết thời gian giữ không bị đụng")
                .containsExactlyInAnyOrder(liveId, recentlyDeletedId);
    }

    @Test
    // Quyết định 2026-09-27: giữ dòng "Tin nhắn đã được thu hồi" trong lịch sử như Zalo
    @DisplayName("Tin thu hồi quá hạn → dòng tin ở lại lịch sử, mất tham chiếu tệp, lần chạy sau không quét lại")
    void cleanup_expiredRecalledMessage_keepsRowAndLeavesCandidateList() {
        // given
        Instant longAgo = Instant.now().minus(40, ChronoUnit.DAYS);
        String recalledId = saveRecalledFileMessage(longAgo, Instant.now().minus(35, ChronoUnit.DAYS));

        // when
        newJob().cleanup();

        // then
        assertThat(remainingOf(List.of(recalledId))).containsExactly(recalledId);
        assertThat(metadataOf(List.of(recalledId))).containsOnlyNulls();
        assertThat(messageRepo.findGcCandidatesOlderThan(Instant.now(), Instant.EPOCH, "", Limit.of(1000)))
                .extracting(MessageEntity::getId)
                .as("không còn gì để job làm với tin này")
                .doesNotContain(recalledId);
    }

    private MessageGcJob newJob() {
        return new MessageGcJob(messageRepo, purgeService, attachmentCleaner, GRACE_PERIOD, TWO_PER_BATCH);
    }

    /** Tin tệp đã thu hồi theo đúng dạng thu hồi để lại: chỉ còn tham chiếu object. */
    private String saveRecalledFileMessage(Instant createdAt, Instant recalledAt) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), conversationId, senderId, null,
                MessageContentType.FILE, null, createdAt);
        message.setAttachmentId("att_" + UlidCreator.nextUlid());
        message.setAttachmentObjectKey("file/2026/08/da-thu-hoi.pdf");
        message.setRecalledAt(recalledAt);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private List<String> metadataOf(List<String> messageIds) {
        return jdbc.queryForList("select metadata::text from messages where id = any(?)", String.class,
                (Object) messageIds.toArray(String[]::new));
    }

    private String saveMessage(Instant createdAt, Instant deletedAt, Instant recalledAt) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), conversationId, senderId, null,
                MessageContentType.TEXT, "tin thử GC", createdAt);
        message.setDeletedAt(deletedAt);
        message.setRecalledAt(recalledAt);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private List<String> remainingOf(List<String> messageIds) {
        return jdbc.queryForList("select id from messages where id = any(?)", String.class,
                (Object) messageIds.toArray(String[]::new));
    }
}
