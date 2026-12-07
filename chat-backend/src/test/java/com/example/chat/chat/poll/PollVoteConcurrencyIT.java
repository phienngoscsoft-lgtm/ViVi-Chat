package com.example.chat.chat.poll;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.common.SimultaneousCalls;
import com.example.chat.common.SimultaneousCalls.Outcome;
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
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Bỏ phiếu đồng thời. Rà soát DB 2026-09-26 (P6): bước "xoá phiếu cũ rồi chèn phiếu
 * mới" không khoá gì, nên bấm nhanh hai phương án của bình chọn một lựa chọn để
 * lại hai phiếu của cùng một người.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Bỏ phiếu đồng thời (PollVoteConcurrencyIT)")
class PollVoteConcurrencyIT {

    private static final int RACE_ROUNDS = 10;

    @Autowired private PollService pollService;
    @Autowired private PollRepository pollRepo;
    @Autowired private PollOptionRepository optionRepo;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "pvc");
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    // P6: hai lượt vote cùng lúc đều không thấy phiếu của nhau để xoá
    @DisplayName("Bình chọn một lựa chọn: bấm hai phương án cùng lúc → người bỏ phiếu chỉ còn đúng một phiếu")
    void vote_twoOptionsOfSingleChoicePollConcurrently_keepsExactlyOneVote() {
        // given
        String voterId = users.create("voter");
        String creatorId = users.create("creator");
        String conversationId = dmProvisioning.getOrCreate(voterId, creatorId).getId();

        for (int round = 0; round < RACE_ROUNDS; round++) {
            String pollId = createSingleChoicePoll(conversationId, creatorId);
            List<String> optionIds = optionRepo.findByPollIdOrderByPositionAsc(pollId).stream()
                    .map(PollOptionEntity::getId).toList();

            // when
            var outcomes = SimultaneousCalls.run(
                    () -> pollService.vote(voterId, pollId, List.of(optionIds.get(0))),
                    () -> pollService.vote(voterId, pollId, List.of(optionIds.get(1))));

            // then
            assertThat(outcomes).as("vòng %d: cả hai lượt bấm đều hợp lệ", round).allMatch(Outcome::succeeded);
            assertThat(jdbc.queryForObject(
                    "select count(*) from poll_votes where poll_id = ? and user_id = ?",
                    Integer.class, pollId, voterId))
                    .as("vòng %d: bình chọn một lựa chọn chỉ giữ một phiếu", round)
                    .isEqualTo(1);
        }
    }

    private String createSingleChoicePoll(String conversationId, String creatorId) {
        String pollId = "poll_" + UlidCreator.nextUlid();
        Instant now = Instant.now();
        pollRepo.save(new PollEntity(pollId, conversationId, creatorId, "Chọn một", false, false, now, now));
        optionRepo.save(new PollOptionEntity("popt_" + UlidCreator.nextUlid(), pollId, "A", 0));
        optionRepo.save(new PollOptionEntity("popt_" + UlidCreator.nextUlid(), pollId, "B", 1));
        return pollId;
    }
}
