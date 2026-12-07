package com.example.chat.common.outbox;

import com.example.chat.centrifugo.CentrifugoClient;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.context.ApplicationEventPublisher;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.*;

/**
 * PERF-01 — push notification phải chạy NGOÀI luồng dispatch outbox.
 *
 * <p>Bối cảnh: luồng dispatch là đơn luồng có chủ ý để giữ thứ tự publish (RT-02).
 * Khi push còn chạy trong chính luồng đó, một tin nhắn gửi vào nhóm N thành viên
 * khiến luồng này chờ N lời gọi Firebase nối tiếp — chặn realtime của toàn hệ thống.
 * Các test dưới đây khoá lại hành vi "publish xong là trả về ngay, không chờ push".
 */
@DisplayName("PERF-01 — Tách push khỏi luồng dispatch realtime")
class PushDispatchIsolationTest {

    /** Thời gian giả lập một lượt push chậm (Firebase treo, nhóm đông thành viên). */
    private static final long SLOW_PUSH_MILLIS = 2000;

    /** Ngưỡng coi là "không bị chặn" — rộng rãi để không flaky trên máy CI tải nặng. */
    private static final long NON_BLOCKING_THRESHOLD_MILLIS = 500;

    private OutboxEventStore outboxEventStore;
    private CentrifugoClient centrifugoClient;
    private ObjectMapper objectMapper;
    private PushNotificationHandler slowHandler;
    private ExecutorService pushExecutor;
    private OutboxService outboxService;

    @BeforeEach
    void setUp() {
        outboxEventStore = mock(OutboxEventStore.class);
        centrifugoClient = mock(CentrifugoClient.class);
        objectMapper = new ObjectMapper();
        slowHandler = mock(PushNotificationHandler.class);
        when(slowHandler.supports("message")).thenReturn(true);

        pushExecutor = Executors.newSingleThreadExecutor();
        outboxService = new OutboxService(
                outboxEventStore,
                centrifugoClient,
                objectMapper,
                mock(ApplicationEventPublisher.class),
                List.of(slowHandler),
                pushExecutor);
    }

    @AfterEach
    void tearDown() {
        pushExecutor.shutdownNow();
    }

    @Test
    @DisplayName("Push chậm 2 giây → processEvent vẫn trả về ngay, không chờ push")
    void processEvent_slowPushHandler_returnsWithoutWaiting() throws Exception {
        // given — event đã claim, publish OK, nhưng handler push treo 2 giây
        CountDownLatch pushStarted = new CountDownLatch(1);
        CountDownLatch pushFinished = new CountDownLatch(1);
        givenClaimedEvent("evt_slow", "chat:room:r1", Map.of("type", "message"));
        doAnswer(invocation -> {
            pushStarted.countDown();
            Thread.sleep(SLOW_PUSH_MILLIS);
            pushFinished.countDown();
            return null;
        }).when(slowHandler).handle(anyString(), any());

        // when
        long startedAt = System.currentTimeMillis();
        outboxService.processEvent("evt_slow");
        long elapsed = System.currentTimeMillis() - startedAt;

        // then — luồng dispatch được trả tự do ngay, không gánh 2 giây của push
        assertThat(elapsed)
                .as("processEvent phải trả về ngay; nếu ≥ %dms nghĩa là push lại chặn luồng dispatch",
                        SLOW_PUSH_MILLIS)
                .isLessThan(NON_BLOCKING_THRESHOLD_MILLIS);

        // và push vẫn thực sự chạy (chỉ là ở luồng khác) — không phải bị nuốt mất
        assertThat(pushStarted.await(2, TimeUnit.SECONDS)).isTrue();
        assertThat(pushFinished.await(5, TimeUnit.SECONDS)).isTrue();
        verify(slowHandler).handle(eq("chat:room:r1"), any());
    }

    @Test
    @DisplayName("Push chạy trên luồng khác luồng gọi processEvent")
    void processEvent_pushRunsOnSeparateThread() throws Exception {
        // given
        givenClaimedEvent("evt_thread", "chat:room:r1", Map.of("type", "message"));
        CountDownLatch done = new CountDownLatch(1);
        StringBuilder pushThreadName = new StringBuilder();
        doAnswer(invocation -> {
            pushThreadName.append(Thread.currentThread().getName());
            done.countDown();
            return null;
        }).when(slowHandler).handle(anyString(), any());

        // when
        String dispatchThreadName = Thread.currentThread().getName();
        outboxService.processEvent("evt_thread");

        // then
        assertThat(done.await(5, TimeUnit.SECONDS)).isTrue();
        assertThat(pushThreadName.toString())
                .as("push phải chạy trên pool riêng, không dùng lại luồng dispatch")
                .isNotEqualTo(dispatchThreadName);
    }

    @Test
    @DisplayName("Push ném lỗi → không ảnh hưởng trạng thái PROCESSED đã ghi")
    void processEvent_pushThrows_eventStaysProcessed() throws Exception {
        // given
        givenClaimedEvent("evt_push_err", "chat:room:r1", Map.of("type", "message"));
        CountDownLatch attempted = new CountDownLatch(1);
        doAnswer(invocation -> {
            attempted.countDown();
            throw new IllegalStateException("Firebase từ chối");
        }).when(slowHandler).handle(anyString(), any());

        // when
        outboxService.processEvent("evt_push_err");

        // then
        assertThat(attempted.await(5, TimeUnit.SECONDS)).isTrue();
        verify(outboxEventStore).markProcessed("evt_push_err");
        verify(outboxEventStore, never()).markFailed(anyString(), anyString());
    }

    private void givenClaimedEvent(String eventId, String channel, Map<String, Object> payload)
            throws Exception {
        String payloadJson = objectMapper.writeValueAsString(payload);
        OutboxEventEntity event = new OutboxEventEntity(eventId, channel, payloadJson, Instant.now());
        when(outboxEventStore.claim(eventId)).thenReturn(event);
        when(centrifugoClient.publish(anyString(), any())).thenReturn(Mono.empty());
    }
}
