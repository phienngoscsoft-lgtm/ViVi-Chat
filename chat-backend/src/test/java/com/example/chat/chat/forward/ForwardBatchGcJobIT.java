package com.example.chat.chat.forward;

import com.example.chat.centrifugo.CentrifugoClient;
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

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Snapshot idempotency của chuyển tiếp chỉ cần sống qua các lượt gửi lại. Rà soát DB
 * 2026-09-26: bảng không có job dọn nào nên phình theo mọi lượt chuyển tiếp.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Dọn snapshot chuyển tiếp (ForwardBatchGcJobIT)")
class ForwardBatchGcJobIT {

    @Autowired private ForwardBatchGcJob gcJob;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "fbg");
    }

    @AfterEach
    void tearDown() {
        jdbc.update("delete from message_forward_batches where caller_user_id in "
                + "(select id from users where starts_with(lower(username), ?))", users.username("").toLowerCase());
        users.deleteAll();
    }

    @Test
    @DisplayName("Snapshot quá 1 ngày bị xoá; snapshot mới (còn có thể bị gửi lại) được giữ")
    void cleanup_deletesOnlySnapshotsPastGracePeriod() {
        // given
        String callerId = users.create("caller");
        String expiredId = saveBatch(callerId, Instant.now().minus(25, ChronoUnit.HOURS));
        String recentId = saveBatch(callerId, Instant.now().minus(1, ChronoUnit.HOURS));

        // when
        gcJob.cleanup();

        // then
        assertThat(batchRepo.existsById(expiredId)).as("snapshot quá hạn").isFalse();
        assertThat(batchRepo.existsById(recentId)).as("snapshot còn trong thời gian thử lại").isTrue();
    }

    private String saveBatch(String callerId, Instant createdAt) {
        String id = "fb_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16);
        batchRepo.save(new MessageForwardBatchEntity(id, callerId, UUID.randomUUID().toString(),
                createdAt, 1, 1, "{}"));
        return id;
    }
}
