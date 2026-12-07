package com.example.chat.chat.dm;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.SimultaneousCalls;
import com.example.chat.common.SimultaneousCalls.Outcome;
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
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Tạo DM đồng thời. Rà soát DB 2026-09-26 (P4): hai người nhắn nhau lần đầu cùng
 * lúc thì một bên đụng UNIQUE(dm_key) và nhận 500 thay vì dùng chung hội thoại.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Tạo DM đồng thời (DmProvisioningConcurrencyIT)")
class DmProvisioningConcurrencyIT {

    private static final int RACE_ROUNDS = 10;

    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PlatformTransactionManager transactionManager;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "dmc");
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    // P4: bên thua cuộc đua từng nhận DataIntegrityViolationException → 500
    @DisplayName("Hai người nhắn nhau lần đầu cùng lúc → cả hai nhận CÙNG một DM có đủ 2 thành viên, không ai lỗi")
    void getOrCreate_bothSidesConcurrently_shareOneConversation() {
        for (int round = 0; round < RACE_ROUNDS; round++) {
            // given
            String alice = users.create("a" + round);
            String bob = users.create("b" + round);

            // when — mỗi bên chạy trong transaction của request như caller thật (DmService.send…)
            var outcomes = SimultaneousCalls.run(
                    () -> inRequestTransaction(() -> dmProvisioning.getOrCreate(alice, bob).getId()),
                    () -> inRequestTransaction(() -> dmProvisioning.getOrCreate(bob, alice).getId()));

            // then
            assertThat(outcomes).as("vòng %d: không bên nào lỗi", round).allMatch(Outcome::succeeded);
            assertThat(outcomes).extracting(Outcome::value)
                    .as("vòng %d: cả hai dùng chung một hội thoại", round)
                    .containsOnly(outcomes.get(0).value());
            String dmKey = ChannelNames.dmKey(alice, bob);
            assertThat(jdbc.queryForObject("select count(*) from conversations where dm_key = ?",
                    Integer.class, dmKey)).as("vòng %d: đúng một DM", round).isEqualTo(1);
            assertThat(jdbc.queryForObject(
                    "select count(*) from conversation_members m join conversations c on c.id = m.conversation_id where c.dm_key = ?",
                    Integer.class, dmKey)).as("vòng %d: DM có đủ 2 thành viên", round).isEqualTo(2);
        }
    }

    private String inRequestTransaction(java.util.function.Supplier<String> work) {
        return new TransactionTemplate(transactionManager).execute(status -> work.get());
    }
}
