package com.example.chat.common.outbox;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.UlidCreator;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Executor;

@Service
public class OutboxService {

    private static final Logger log = LoggerFactory.getLogger(OutboxService.class);

    /** Thời gian tối đa chờ Centrifugo xác nhận publish trước khi coi là lỗi. */
    private static final Duration PUBLISH_TIMEOUT = Duration.ofSeconds(3);

    private final OutboxEventStore outboxEventStore;
    private final CentrifugoClient centrifugoClient;
    private final ObjectMapper objectMapper;
    private final ApplicationEventPublisher eventPublisher;
    private final List<PushNotificationHandler> pushHandlers;
    private final Executor pushExecutor;

    public OutboxService(OutboxEventStore outboxEventStore,
                         CentrifugoClient centrifugoClient,
                         ObjectMapper objectMapper,
                         ApplicationEventPublisher eventPublisher,
                         List<PushNotificationHandler> pushHandlers,
                         @Qualifier(OutboxAsyncConfig.PUSH_EXECUTOR_BEAN) Executor pushExecutor) {
        this.outboxEventStore = outboxEventStore;
        this.centrifugoClient = centrifugoClient;
        this.objectMapper = objectMapper;
        this.eventPublisher = eventPublisher;
        this.pushHandlers = pushHandlers;
        this.pushExecutor = pushExecutor;
    }

    /**
     * Ghi sự kiện vào outbox table. Cần chạy trong transaction hiện tại của RoomService.
     */
    @Transactional
    public void saveEvent(String channel, Object payload) {
        try {
            String jsonPayload = objectMapper.writeValueAsString(payload);
            String id = "evt_" + UlidCreator.nextUlid();
            outboxEventStore.insert(new OutboxEventEntity(id, channel, jsonPayload, Instant.now()));
            log.debug("Saved outbox event: id={}, channel={}", id, channel);

            // Publish Spring event để xử lý ngay sau khi transaction commit thành công
            eventPublisher.publishEvent(new OutboxEventCreatedEvent(id));
        } catch (JsonProcessingException e) {
            log.error("Failed to serialize outbox event payload for channel={}", channel, e);
            throw new IllegalArgumentException("Failed to serialize outbox event", e);
        }
    }

    /**
     * Gửi sự kiện qua Centrifugo rồi (nếu thành công) đẩy push notification.
     *
     * <p><b>RT-03:</b> Không giữ transaction/row-lock DB suốt lời gọi mạng. Vòng đời chia
     * ba pha: {@code claim} (transaction ngắn, nhả lock) → publish + push <b>ngoài</b>
     * transaction → {@code markProcessed}/{@code markFailed} (transaction ngắn). Phương thức
     * này KHÔNG được annotate {@code @Transactional}: nó chỉ điều phối, các ranh giới
     * transaction nằm ở {@link OutboxEventStore}.
     */
    public void processEvent(String eventId) {
        OutboxEventEntity event = outboxEventStore.claim(eventId);
        if (event == null) {
            // Không có gì để xử lý, hoặc worker khác đang xử lý event này.
            return;
        }

        String channel = event.getChannel();
        String payloadJson = event.getPayload();

        // Gọi mạng NGOÀI transaction — connection + row-lock đã được nhả ở claim().
        try {
            Object data = objectMapper.readValue(payloadJson, Object.class);
            log.debug("Outbox publishing: id={} channel={} attempt={}",
                    eventId, channel, event.getRetryCount());

            centrifugoClient.publish(channel, data).block(PUBLISH_TIMEOUT);
        } catch (Exception e) {
            log.error("Failed to publish outbox event id={}: {}", eventId, e.getMessage());
            outboxEventStore.markFailed(eventId, e.getMessage());
            return;
        }

        outboxEventStore.markProcessed(eventId);
        log.debug("Outbox event processed successfully: id={}", eventId);

        // PERF-01: đẩy push sang pool riêng thay vì chạy tại chỗ. Chạy tại chỗ nghĩa là
        // luồng dispatch đơn (giữ thứ tự publish — RT-02) phải chờ hết N lời gọi Firebase
        // của cả nhóm, chặn realtime của mọi hội thoại khác trong lúc đó.
        //
        // Lỗi push vẫn không ảnh hưởng trạng thái PROCESSED của event (như trước).
        pushExecutor.execute(() -> {
            try {
                triggerPushNotifications(channel, payloadJson);
            } catch (Exception pe) {
                log.error("Failed to trigger push notifications for event={}: {}", eventId, pe.getMessage());
            }
        });
    }

    /**
     * Dispatch push notification cho {@code eventType} tới handler tương ứng của feature.
     * {@code common/outbox} không biết chi tiết nghiệp vụ — mỗi feature tự đăng ký một
     * {@link PushNotificationHandler} (BE-02).
     */
    @SuppressWarnings("unchecked")
    private void triggerPushNotifications(String channel, String payloadJson) {
        Map<String, Object> payload;
        try {
            payload = objectMapper.readValue(payloadJson, Map.class);
        } catch (Exception e) {
            log.error("Failed to parse outbox payload for push dispatch, channel={}: {}", channel, e.getMessage());
            return;
        }
        if (payload == null) {
            return;
        }

        String eventType = (String) payload.get("type");
        for (PushNotificationHandler handler : pushHandlers) {
            if (!handler.supports(eventType)) {
                continue;
            }
            try {
                handler.handle(channel, payload);
            } catch (Exception e) {
                // Lỗi một handler không được cản handler khác hay ảnh hưởng trạng thái event.
                log.error("Push handler {} lỗi cho eventType={} channel={}: {}",
                        handler.getClass().getSimpleName(), eventType, channel, e.getMessage());
            }
        }
    }
}
