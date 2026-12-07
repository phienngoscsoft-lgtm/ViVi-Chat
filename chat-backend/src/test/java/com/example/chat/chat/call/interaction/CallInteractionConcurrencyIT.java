package com.example.chat.chat.call.interaction;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.call.CallDtos;
import com.example.chat.chat.call.CallLifecycleService;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.common.ApiException;
import com.example.chat.common.SimultaneousCalls;
import com.example.chat.common.SimultaneousCalls.Outcome;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Bình chọn và Hỏi–Đáp trong cuộc gọi (022) khi nhiều thao tác va nhau. Rà soát DB
 * 2026-09-26: các luật "khoá phiếu sau submit", "một poll mở/lúc" và bộ đếm upvote
 * đều là kiểm-rồi-ghi không khoá gì, nên bấm đúp hoặc bấm cùng lúc làm sai số liệu.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Bình chọn / Hỏi–Đáp trong cuộc gọi khi thao tác đồng thời (CallInteractionConcurrencyIT)")
class CallInteractionConcurrencyIT {

    private static final int RACE_ROUNDS = 10;

    @Autowired private CallLifecycleService callService;
    @Autowired private CallPollService pollService;
    @Autowired private CallQuestionService questionService;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "cic");
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    /** Cuộc gọi DM host→guest đã nhấc máy: cả hai JOINED. */
    private record LiveCall(String id, String hostId, String guestId) {}

    private LiveCall liveCall(int round) {
        String hostId = users.create("host" + round);
        String guestId = users.create("guest" + round);
        String conversationId = dmProvisioning.getOrCreate(hostId, guestId).getId();
        String callId = callService.createCall(hostId,
                new CallDtos.CreateCallRequest(conversationId, null, "audio")).call().id();
        callService.accept(guestId, callId);
        return new LiveCall(callId, hostId, guestId);
    }

    private static String errorCodeOf(Outcome<?> outcome) {
        return outcome.error() instanceof ApiException apiError ? apiError.getCode() : null;
    }

    @Nested
    @DisplayName("Bình chọn")
    class Polls {

        @Test
        // R3 "khoá phiếu sau submit": hai lượt bấm cùng chưa thấy phiếu của nhau
        @DisplayName("Bình chọn một lựa chọn, bấm hai phương án cùng lúc → chỉ một phiếu được ghi, lượt kia nhận 409 ALREADY_VOTED")
        void vote_twoOptionsConcurrently_recordsOnlyOneBallot() {
            for (int round = 0; round < RACE_ROUNDS; round++) {
                // given
                var call = liveCall(round);
                var poll = pollService.createPoll(call.hostId(), call.id(),
                        new CallInteractionDtos.CreatePollRequest("Chọn một", "single", List.of("A", "B")));
                String firstOption = poll.options().get(0).optionId();
                String secondOption = poll.options().get(1).optionId();

                // when
                var outcomes = SimultaneousCalls.run(
                        () -> pollService.vote(call.guestId(), call.id(), poll.id(), List.of(firstOption)),
                        () -> pollService.vote(call.guestId(), call.id(), poll.id(), List.of(secondOption)));

                // then
                assertThat(jdbc.queryForObject(
                        "select count(*) from call_poll_votes where poll_id = ? and user_id = ?",
                        Integer.class, poll.id(), call.guestId()))
                        .as("vòng %d: người bỏ phiếu chỉ có một phiếu", round)
                        .isEqualTo(1);
                assertThat(outcomes).extracting(CallInteractionConcurrencyIT::errorCodeOf)
                        .as("vòng %d: lượt thua bị từ chối như khi bấm tuần tự", round)
                        .containsExactlyInAnyOrder(null, "ALREADY_VOTED");
            }
        }

        @Test
        // R6 "một poll mở/lúc": hai lượt tạo cùng qua bước kiểm poll đang mở
        @DisplayName("Host bấm đúp nút tạo bình chọn → cuộc gọi chỉ có một bình chọn mở, lượt kia nhận 409 POLL_ALREADY_OPEN")
        void createPoll_doubleSubmit_leavesExactlyOneOpenPoll() {
            for (int round = 0; round < RACE_ROUNDS; round++) {
                // given
                var call = liveCall(round);
                var request = new CallInteractionDtos.CreatePollRequest("Chọn một", "single", List.of("A", "B"));

                // when
                var outcomes = SimultaneousCalls.run(
                        () -> pollService.createPoll(call.hostId(), call.id(), request),
                        () -> pollService.createPoll(call.hostId(), call.id(), request));

                // then
                assertThat(jdbc.queryForObject(
                        "select count(*) from call_polls where call_id = ? and not closed",
                        Integer.class, call.id()))
                        .as("vòng %d: đúng một bình chọn đang mở", round)
                        .isEqualTo(1);
                assertThat(outcomes).extracting(CallInteractionConcurrencyIT::errorCodeOf)
                        .as("vòng %d: lượt thua nhận 409 thay vì 500", round)
                        .containsExactlyInAnyOrder(null, "POLL_ALREADY_OPEN");
            }
        }
    }

    @Nested
    @DisplayName("Hỏi–Đáp")
    class Questions {

        @Test
        // upvote_count từng được cộng trong Java rồi ghi đè cả dòng
        @DisplayName("Hai người upvote cùng một câu hỏi cùng lúc → bộ đếm tăng đủ 2")
        void upvote_twoParticipantsConcurrently_countsBoth() {
            for (int round = 0; round < RACE_ROUNDS; round++) {
                // given
                var call = liveCall(round);
                String questionId = questionService.ask(call.guestId(), call.id(), "Khi nào chốt?").id();

                // when
                var outcomes = SimultaneousCalls.run(
                        () -> questionService.upvote(call.hostId(), call.id(), questionId, true),
                        () -> questionService.upvote(call.guestId(), call.id(), questionId, true));

                // then
                assertThat(outcomes).as("vòng %d: cả hai upvote đều hợp lệ", round).allMatch(Outcome::succeeded);
                assertThat(upvoteCountOf(questionId))
                        .as("vòng %d: không upvote nào bị ghi đè mất", round)
                        .isEqualTo(2);
            }
        }

        @Test
        // Lượt bấm sau từng đụng khoá chính call_question_upvotes và nhận 500
        @DisplayName("Một người bấm đúp upvote → cả hai lượt thành công, bộ đếm chỉ tăng 1")
        void upvote_doubleSubmitBySameUser_countsOnce() {
            for (int round = 0; round < RACE_ROUNDS; round++) {
                // given
                var call = liveCall(round);
                String questionId = questionService.ask(call.guestId(), call.id(), "Khi nào chốt?").id();

                // when
                var outcomes = SimultaneousCalls.run(
                        () -> questionService.upvote(call.hostId(), call.id(), questionId, true),
                        () -> questionService.upvote(call.hostId(), call.id(), questionId, true));

                // then
                assertThat(outcomes).as("vòng %d: upvote là idempotent, không lượt nào lỗi", round)
                        .allMatch(Outcome::succeeded);
                assertThat(upvoteCountOf(questionId))
                        .as("vòng %d: mỗi người chỉ tính một upvote", round)
                        .isEqualTo(1);
            }
        }

        private int upvoteCountOf(String questionId) {
            return jdbc.queryForObject(
                    "select upvote_count from call_questions where id = ?", Integer.class, questionId);
        }
    }
}
