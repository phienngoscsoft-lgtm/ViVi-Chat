package com.example.chat.common.outbox;

import com.example.chat.centrifugo.CentrifugoClient;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.stream.IntStream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * RT-02 — Đường dispatch outbox phải publish tuần tự theo đúng thứ tự commit,
 * không bị đảo do chạy trên pool @Async đa luồng.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Outbox dispatch — bảo đảm thứ tự publish (RT-02)")
class OutboxOrderingIT {

    @Autowired
    private OutboxService outboxService;

    @Autowired
    private OutboxEventRepository outboxEventRepo;

    @Autowired
    private OutboxEventScheduler outboxEventScheduler;

    @MockBean
    private CentrifugoClient centrifugoClient;

    /** Ghi lại thứ tự `seq` mà Centrifugo thực sự nhận được khi publish. */
    private final List<Integer> publishedSeq = new CopyOnWriteArrayList<>();

    /** Khi bật, mock Centrifugo "hồi phục" và bắt đầu ghi nhận publish thành công. */
    private final AtomicBoolean recovered = new AtomicBoolean(true);

    @BeforeEach
    void setUp() {
        publishedSeq.clear();
        recovered.set(true);
        when(centrifugoClient.publish(any(), any())).thenAnswer(invocation -> {
            if (!recovered.get()) {
                // Giả lập Centrifugo đang sập ở đường dispatch tức thì → event bị đánh FAILED,
                // buộc phải phục hồi qua scheduler.
                return Mono.error(new RuntimeException("Centrifugo is down"));
            }
            Object data = invocation.getArgument(1);
            if (data instanceof Map<?, ?> payload && payload.get("seq") instanceof Number seq) {
                publishedSeq.add(seq.intValue());
            }
            return Mono.just(Map.of());
        });
        outboxEventRepo.deleteAll();
    }

    @Test
    @DisplayName("Nhiều event cùng channel commit lần lượt → publish đúng thứ tự commit (0..N-1), không đảo")
    void multipleEventsSameChannel_publishedInCommitOrder() {
        // given — 50 event trên cùng một channel, seq tăng dần theo thứ tự commit
        String channel = "chat:dm:order-test";
        int total = 50;

        // when — mỗi saveEvent commit trong transaction riêng → bắn AFTER_COMMIT tuần tự
        for (int seq = 0; seq < total; seq++) {
            outboxService.saveEvent(channel, Map.of("type", "test", "seq", seq, "ts", seq));
        }

        // then — executor đơn luồng publish đủ và đúng thứ tự 0,1,2,...,N-1
        await().atMost(10, TimeUnit.SECONDS)
                .untilAsserted(() -> assertThat(publishedSeq).hasSize(total));

        assertThat(publishedSeq)
                .as("event phải publish theo đúng thứ tự commit, không bị đảo do pool đa luồng")
                .containsExactlyElementsOf(IntStream.range(0, total).boxed().toList());
    }

    @Test
    @DisplayName("Event phục hồi qua scheduler cũng publish đúng thứ tự (không chạy song song đường dispatch tức thì)")
    void eventsRecoveredByScheduler_publishedInCommitOrder() {
        // given — Centrifugo "sập": mọi publish ở đường dispatch tức thì thất bại → event FAILED
        String channel = "chat:dm:scheduler-order";
        int total = 15; // gọn trong một trang findProcessableEvents (page size 20)
        recovered.set(false);

        for (int seq = 0; seq < total; seq++) {
            outboxService.saveEvent(channel, Map.of("type", "test", "seq", seq, "ts", seq));
        }
        await().atMost(10, TimeUnit.SECONDS).untilAsserted(() ->
                assertThat(outboxEventRepo.findAll())
                        .as("tất cả event phải rơi vào FAILED trước khi scheduler phục hồi")
                        .hasSize(total)
                        .allMatch(e -> "FAILED".equals(e.getStatus())));

        // when — Centrifugo hồi phục, scheduler quét và đẩy các FAILED vào đúng làn dispatch đơn luồng
        recovered.set(true);
        outboxEventScheduler.processPendingEvents();

        // then — dù đi đường phục hồi, thứ tự publish vẫn là thứ tự commit 0..N-1
        await().atMost(10, TimeUnit.SECONDS)
                .untilAsserted(() -> assertThat(publishedSeq).hasSize(total));
        assertThat(publishedSeq)
                .as("scheduler phải giữ nguyên thứ tự created_at ASC khi phục hồi, không đảo")
                .containsExactlyElementsOf(IntStream.range(0, total).boxed().toList());
    }
}
