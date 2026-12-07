package com.example.chat.chat.call;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.common.ApiException;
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
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Hai bên cùng bấm gọi nhau. Spec 017 (edge case): cuộc thứ hai phải NỐI VÀO cuộc
 * có sẵn. Rà soát DB 2026-09-26 (P7): bên thua từng đụng unique
 * {@code uq_calls_live_per_conversation} và nhận 500.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Cuộc gọi khi hai bên thao tác đồng thời (CallCreateConcurrencyIT)")
class CallCreateConcurrencyIT {

    private static final int RACE_ROUNDS = 10;

    @Autowired private CallLifecycleService callService;
    @Autowired private CallRepository callRepo;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "ccc");
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    // P7 + spec 017 edge case "hai người bấm gọi gần đồng thời"
    @DisplayName("Hai bên cùng bấm gọi nhau → cả hai vào CÙNG một cuộc gọi, không ai nhận lỗi hay 'máy bận'")
    void createCall_bothSidesConcurrently_joinSameCall() {
        for (int round = 0; round < RACE_ROUNDS; round++) {
            // given
            String alice = users.create("a" + round);
            String bob = users.create("b" + round);
            String conversationId = dmProvisioning.getOrCreate(alice, bob).getId();
            var request = new CallDtos.CreateCallRequest(conversationId, null, "audio");

            // when
            var outcomes = SimultaneousCalls.run(
                    () -> callService.createCall(alice, request),
                    () -> callService.createCall(bob, request));

            // then
            assertThat(outcomes).as("vòng %d: không bên nào lỗi", round).allMatch(Outcome::succeeded);
            assertThat(outcomes).extracting(outcome -> outcome.value().call().id())
                    .as("vòng %d: cả hai ở trong cùng một cuộc gọi", round)
                    .containsOnly(outcomes.get(0).value().call().id());
            assertThat(jdbc.queryForList(
                    "select status from calls where conversation_id = ?", String.class, conversationId))
                    .as("vòng %d: đúng một cuộc gọi, đang diễn ra — không có bản ghi 'máy bận' thừa", round)
                    .containsExactly(CallEntity.STATUS_ACTIVE);
        }
    }

    @Test
    // Rà soát DB 2026-09-26: participant JOINED được ghi trước khi biết cuộc gọi đã kết thúc
    @DisplayName("Nhấc máy cầm bản đọc cũ ngay sau khi người gọi huỷ → 410, người được gọi vẫn là cuộc gọi nhỡ (không thành JOINED)")
    void acceptWithStaleRingingRead_afterCancel_keepsCalleeMissed() {
        // given — bên nhấc máy đã đọc cuộc gọi lúc còn đổ chuông, rồi người gọi huỷ xong
        String alice = users.create("caller");
        String bob = users.create("callee");
        String conversationId = dmProvisioning.getOrCreate(alice, bob).getId();
        String callId = callService.createCall(alice,
                new CallDtos.CreateCallRequest(conversationId, null, "audio")).call().id();
        CallEntity ringingAsSeenByCallee = callRepo.findById(callId).orElseThrow();
        callService.cancel(alice, callId);

        // when / then
        assertThatThrownBy(() -> callService.join(bob, ringingAsSeenByCallee))
                .isInstanceOfSatisfying(ApiException.class,
                        e -> assertThat(e.getStatus()).isEqualTo(HttpStatus.GONE));
        String calleeState = jdbc.queryForObject(
                "select state from call_participants where call_id = ? and user_id = ?",
                String.class, callId, bob);
        assertThat(calleeState).isEqualTo(CallParticipantEntity.STATE_MISSED);
    }

    @Test
    // Rà soát DB 2026-09-26: accept từng lưu cả dòng calls bằng bản đọc lúc cuộc gọi
    // còn đổ chuông — ghi đè ENDED mà cancel vừa chốt, cuộc gọi đã huỷ sống lại
    @DisplayName("Người được gọi nhấc máy đúng lúc người gọi huỷ → huỷ đã thành công thì cuộc gọi kết thúc, không bị lượt nhấc máy hồi sinh")
    void acceptWhileCallerCancels_cancelledCallStaysEnded() {
        for (int round = 0; round < RACE_ROUNDS; round++) {
            // given — cuộc gọi đang đổ chuông
            String alice = users.create("caller" + round);
            String bob = users.create("callee" + round);
            String conversationId = dmProvisioning.getOrCreate(alice, bob).getId();
            String callId = callService.createCall(alice,
                    new CallDtos.CreateCallRequest(conversationId, null, "audio")).call().id();

            // when
            var outcomes = SimultaneousCalls.<Object>run(
                    () -> callService.accept(bob, callId),
                    () -> {
                        callService.cancel(alice, callId);
                        return null;
                    });

            // then
            boolean accepted = outcomes.get(0).succeeded();
            boolean cancelled = outcomes.get(1).succeeded();
            String status = jdbc.queryForObject("select status from calls where id = ?", String.class, callId);
            assertThat(accepted || cancelled).as("vòng %d: ít nhất một bên thành công", round).isTrue();
            // Hai bên cùng thành công là hợp lệ (người gọi gác máy ngay khi bên kia vừa
            // nghe) — miễn cuộc gọi kết thúc. Sai là: huỷ báo thành công mà cuộc gọi vẫn ACTIVE.
            assertThat(status).as("vòng %d: (nhấc=%s, huỷ=%s)", round, accepted, cancelled)
                    .isEqualTo(cancelled ? CallEntity.STATUS_ENDED : CallEntity.STATUS_ACTIVE);
        }
    }
}
