package com.example.chat.common.outbox;

import com.example.chat.centrifugo.CentrifugoClient;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.context.ApplicationEventPublisher;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("OutboxService — điều phối publish (ngoài transaction) và dispatch push theo handler")
class OutboxServiceTest {

    private OutboxEventStore outboxEventStore;
    private CentrifugoClient centrifugoClient;
    private ObjectMapper objectMapper;
    private ApplicationEventPublisher eventPublisher;
    private PushNotificationHandler messageHandler;

    private OutboxService outboxService;

    @BeforeEach
    void setUp() {
        outboxEventStore = mock(OutboxEventStore.class);
        centrifugoClient = mock(CentrifugoClient.class);
        objectMapper = new ObjectMapper();
        eventPublisher = mock(ApplicationEventPublisher.class);
        messageHandler = mock(PushNotificationHandler.class);
        when(messageHandler.supports("message")).thenReturn(true);

        // Executor chạy ngay trên luồng gọi: các test dưới đây kiểm tra *điều phối*
        // (handler nào được gọi với payload nào), không kiểm tra tính bất đồng bộ.
        // Việc push chạy ngoài luồng dispatch được phủ riêng ở PushDispatchIsolationTest.
        outboxService = new OutboxService(
                outboxEventStore,
                centrifugoClient,
                objectMapper,
                eventPublisher,
                List.of(messageHandler),
                Runnable::run);
    }

    /** Dựng event đã được claim (store.claim trả về) để processEvent chỉ còn publish + dispatch. */
    private void givenClaimedEvent(String eventId, String channel, Map<String, Object> payload)
            throws Exception {
        String payloadJson = objectMapper.writeValueAsString(payload);
        OutboxEventEntity event = new OutboxEventEntity(eventId, channel, payloadJson, Instant.now());
        when(outboxEventStore.claim(eventId)).thenReturn(event);
        when(centrifugoClient.publish(eq(channel), any())).thenReturn(Mono.just(Map.of("ok", true)));
    }

    @Nested
    @DisplayName("Điều phối publish")
    class Publish {

        @Test
        @DisplayName("Publish thành công → markProcessed + dispatch tới handler đúng eventType")
        void shouldMarkProcessedAndDispatch_whenPublishSucceeds() throws Exception {
            // given
            String eventId = "evt_123";
            String channel = "chat:dm:u1_u2";
            givenClaimedEvent(eventId, channel, Map.of(
                    "type", "message", "from", "u1", "to", "u2", "text", "Xin chào"));

            // when
            outboxService.processEvent(eventId);

            // then — publish đúng 1 lần, PROCESSED (không FAILED), handler nhận đúng channel + payload
            verify(centrifugoClient, times(1)).publish(eq(channel), any());
            verify(outboxEventStore, times(1)).markProcessed(eventId);
            verify(outboxEventStore, never()).markFailed(any(), any());

            ArgumentCaptor<Map<String, Object>> payloadCaptor = ArgumentCaptor.forClass(Map.class);
            verify(messageHandler, times(1)).handle(eq(channel), payloadCaptor.capture());
            assertThat(payloadCaptor.getValue().get("to")).isEqualTo("u2");
        }

        @Test
        @DisplayName("Publish lỗi → markFailed, KHÔNG markProcessed và KHÔNG dispatch push")
        void shouldMarkFailedAndSkipDispatch_whenPublishFails() throws Exception {
            // given — Centrifugo trả lỗi
            String eventId = "evt_fail";
            String channel = "chat:dm:u1_u2";
            String payloadJson = objectMapper.writeValueAsString(Map.of(
                    "type", "message", "from", "u1", "to", "u2", "text", "hi"));
            OutboxEventEntity event = new OutboxEventEntity(eventId, channel, payloadJson, Instant.now());
            when(outboxEventStore.claim(eventId)).thenReturn(event);
            when(centrifugoClient.publish(eq(channel), any()))
                    .thenReturn(Mono.error(new RuntimeException("Centrifugo down")));

            // when
            outboxService.processEvent(eventId);

            // then
            verify(outboxEventStore, times(1)).markFailed(eq(eventId), any());
            verify(outboxEventStore, never()).markProcessed(any());
            verify(messageHandler, never()).handle(any(), any());
        }

        @Test
        @DisplayName("Không giành được event (claim trả null) → không publish, không dispatch")
        void shouldDoNothing_whenClaimReturnsNull() {
            // given — worker khác đang xử lý hoặc event đã PROCESSED
            String eventId = "evt_none";
            when(outboxEventStore.claim(eventId)).thenReturn(null);

            // when
            outboxService.processEvent(eventId);

            // then
            verify(centrifugoClient, never()).publish(any(), any());
            verify(outboxEventStore, never()).markProcessed(any());
            verify(outboxEventStore, never()).markFailed(any(), any());
            verify(messageHandler, never()).handle(any(), any());
        }
    }

    @Nested
    @DisplayName("Dispatch push theo handler")
    class Dispatch {

        @Test
        @DisplayName("Không handler nào hỗ trợ eventType → không lỗi, không handler nào được gọi")
        void shouldNotDispatch_whenNoHandlerSupportsEventType() throws Exception {
            // given — eventType lạ, messageHandler chỉ support "message"
            String eventId = "evt_unknown";
            String channel = "chat:dm:u1_u2";
            givenClaimedEvent(eventId, channel, Map.of("type", "some.unknown.event"));

            // when
            outboxService.processEvent(eventId);

            // then — vẫn PROCESSED bình thường, không handler nào chạy
            verify(outboxEventStore, times(1)).markProcessed(eventId);
            verify(messageHandler, never()).handle(any(), any());
        }

        @Test
        @DisplayName("Handler ném exception → event vẫn PROCESSED, lỗi push không lan ra ngoài")
        void shouldKeepProcessed_whenHandlerThrows() throws Exception {
            // given — publish đã thành công, nhưng handler push lỗi
            String eventId = "evt_handler_err";
            String channel = "chat:dm:u1_u2";
            givenClaimedEvent(eventId, channel, Map.of("type", "message", "from", "u1", "to", "u2"));
            doThrow(new RuntimeException("push provider down"))
                    .when(messageHandler).handle(eq(channel), any());

            // when
            outboxService.processEvent(eventId);

            // then — trạng thái đã publish không bị rollback vì lỗi push
            verify(outboxEventStore, times(1)).markProcessed(eventId);
            verify(outboxEventStore, never()).markFailed(any(), any());
        }
    }
}
