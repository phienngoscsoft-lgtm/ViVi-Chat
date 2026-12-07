package com.example.chat.chat.message;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Phân vùng {@code messages_default} phải luôn rỗng. Rà soát DB 2026-09-26: có tháng
 * thiếu phân vùng thì tin rơi vào default, Postgres từ chối tạo phân vùng cho tháng đó,
 * và cả tháng dồn tiếp vào default mà trước đây không ai được báo.
 */
@SpringBootTest
@ActiveProfiles("test")
@ExtendWith(OutputCaptureExtension.class)
@DisplayName("Cảnh báo tin rơi vào messages_default (MessagePartitionSchedulerIT)")
class MessagePartitionSchedulerIT {

    /** Không migration / scheduler nào tạo phân vùng cho năm này — tin chắc chắn vào default. */
    private static final Instant MONTH_WITHOUT_PARTITION = Instant.parse("2099-01-15T10:00:00Z");
    private static final String DEFAULT_PARTITION_ALERT = "messages_default đang giữ";

    @Autowired private MessagePartitionScheduler partitionScheduler;
    @Autowired private MessageRepository messageRepo;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "mps");
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    @DisplayName("messages_default có tin → log ERROR nêu rõ và chỉ tới runbook")
    void defaultPartitionHoldsMessages_logsErrorPointingToRunbook(CapturedOutput output) {
        // given
        String senderId = users.create("sender");
        String conversationId = dmProvisioning.getOrCreate(senderId, users.create("peer")).getId();
        messageRepo.jdbcSave(new MessageEntity("m_" + UlidCreator.nextUlid(), conversationId, senderId, null,
                MessageContentType.TEXT, "tin của tháng thiếu phân vùng", MONTH_WITHOUT_PARTITION));

        // when
        partitionScheduler.alertIfDefaultPartitionHoldsMessages();

        // then
        assertThat(output.getOut())
                .contains(DEFAULT_PARTITION_ALERT)
                .contains("deploy-runbook-onprem.md");
    }

    @Test
    @DisplayName("messages_default rỗng → không cảnh báo gì")
    void defaultPartitionEmpty_logsNothing(CapturedOutput output) {
        partitionScheduler.alertIfDefaultPartitionHoldsMessages();

        assertThat(output.getOut()).doesNotContain(DEFAULT_PARTITION_ALERT);
    }
}
