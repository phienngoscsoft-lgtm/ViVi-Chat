package com.example.chat.chat.recall;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.pin.MessagePinRepository;
import com.example.chat.chat.pin.PinService;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentMatcher;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import reactor.core.publisher.Mono;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.Mockito.after;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Thu hồi va chạm với một thao tác khác trên CÙNG tin (rà soát DB 2026-09-26).
 *
 * <p>Mỗi test giữ transaction của bên thứ nhất mở tới đúng điểm va chạm — bên kia đã
 * chạy tới bước ghi và đang chờ khoá dòng, hoặc đã chạy xong hẳn — rồi mới commit. Thứ
 * tự xen kẽ vì vậy là tất định, không trông vào may rủi như chạy song song nhiều vòng.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Thu hồi đúng lúc có thao tác khác trên cùng tin (RecallConcurrencyIT)")
class RecallConcurrencyIT {

    private static final Duration COLLISION_TIMEOUT = Duration.ofSeconds(10);
    private static final Duration LOCK_POLL_INTERVAL = Duration.ofMillis(20);

    @Autowired private RecallService recallService;
    @Autowired private MessageService messageService;
    @Autowired private PinService pinService;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessagePinRepository pinRepo;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private PlatformTransactionManager transactionManager;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private ExecutorService otherSide;
    private String aliceId;
    private String bobId;
    private String dmId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "rcc");
        aliceId = users.create("alice");
        bobId = users.create("bob");
        dmId = dmProvisioning.getOrCreate(aliceId, bobId).getId();
        otherSide = Executors.newSingleThreadExecutor();
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        otherSide.shutdownNow();
        users.deleteAll();
    }

    @Test
    @DisplayName("Trả lời gửi đúng lúc tin gốc bị thu hồi → tin trả lời không giữ trích đoạn nội dung")
    void replySentWhileOriginalIsRecalled_doesNotKeepSnippet() throws Exception {
        // given
        String originalId = send(aliceId, "số tài khoản 0123456789", null);
        AtomicReference<String> replyId = new AtomicReference<>();

        // when — Bob đã lưu tin trả lời (chép trích đoạn) nhưng chưa commit thì Alice thu hồi
        runHoldingTransactionUntilCollision(
                () -> replyId.set(send(bobId, "ok đã nhận", originalId)),
                () -> recallService.recall(aliceId, originalId));

        // then
        var reply = jdbc.queryForMap(
                "select reply_to_snippet, reply_to_is_recalled from messages where id = ?", replyId.get());
        assertThat(reply.get("reply_to_snippet")).as("trích đoạn nội dung đã thu hồi").isNull();
        assertThat(reply.get("reply_to_is_recalled")).isEqualTo(true);
    }

    @Test
    @DisplayName("Ghim đúng lúc tin bị thu hồi → tin không còn ghim, lịch sử ghim không giữ trích đoạn")
    void pinWhileRecalling_leavesNoPinAndNoPreview() throws Exception {
        // given
        String messageId = send(aliceId, "mật khẩu wifi: hoa-sen-2026", null);

        // when — Bob đã ghim (sự kiện ghim chụp trích đoạn) nhưng chưa commit thì Alice thu hồi
        runHoldingTransactionUntilCollision(
                () -> pinService.setPin(bobId, messageId, true),
                () -> recallService.recall(aliceId, messageId));

        // then
        assertThat(pinRepo.findById(messageId)).as("thu hồi phải tự gỡ ghim").isEmpty();
        assertThat(jdbc.queryForList(
                "select message_preview from message_pin_events where message_id = ?", String.class, messageId))
                .as("sự kiện ghim và sự kiện bỏ ghim do thu hồi")
                .isNotEmpty()
                .allMatch(String::isEmpty);
    }

    @Test
    @DisplayName("Hai lượt thu hồi cùng một tin → cùng recalledAt, sự kiện message.recalled chỉ phát một lần")
    void twoRecallsAtOnce_publishRecalledEventOnce() throws Exception {
        // given
        String messageId = send(aliceId, "gửi nhầm", null);
        AtomicReference<MessageRecallDtos.RecallResponse> first = new AtomicReference<>();

        // when — lượt thứ nhất đã ghi nhưng chưa commit thì lượt thứ hai tới (vd bấm từ máy khác)
        var second = runHoldingTransactionUntilCollision(
                () -> first.set(recallService.recall(aliceId, messageId)),
                () -> recallService.recall(aliceId, messageId));

        // then
        assertThat(second.recalledAt()).isEqualTo(first.get().recalledAt());
        verify(centrifugoClient, after(1500).times(1)).publish(any(), argThat(isRecalledEventOf(messageId)));
    }

    @Test
    @DisplayName("Thu hồi đúng lúc hội thoại bị xoá mềm (giải tán nhóm) → tin vẫn ở trạng thái đã xoá")
    void recallWhileConversationIsSoftDeleted_keepsDeletedAt() throws Exception {
        // given
        String messageId = send(aliceId, "tin sắp bị xoá mềm", null);

        // when — lượt xoá mềm cả hội thoại đã ghi nhưng chưa commit thì Alice thu hồi
        runHoldingTransactionUntilCollision(
                () -> messageRepo.softDeleteAllInConversation(dmId, Instant.now()),
                () -> recallService.recall(aliceId, messageId));

        // then
        var row = jdbc.queryForMap("select deleted_at, recalled_at from messages where id = ?", messageId);
        assertThat(row.get("deleted_at")).as("thu hồi không được ghi đè mốc xoá mềm").isNotNull();
        assertThat(row.get("recalled_at")).isNotNull();
    }

    private String send(String senderId, String text, String replyToMessageId) {
        var request = new DmDtos.SendMessageRequest(
                text, null, replyToMessageId, null, null, null, null, null, null, null, null);
        return messageService.persist(dmId, senderId, request).message().getId();
    }

    /**
     * Chạy {@code firstSide} trong một transaction; ngay trước khi commit, cho
     * {@code secondSide} chạy trên luồng khác và chờ nó tới điểm va chạm (xong hẳn, hoặc
     * đang chờ khoá dòng mà firstSide giữ). Trả kết quả của secondSide khi cả hai đã xong.
     */
    private <T> T runHoldingTransactionUntilCollision(Runnable firstSide, Callable<T> secondSide)
            throws Exception {
        AtomicReference<Future<T>> second = new AtomicReference<>();
        new TransactionTemplate(transactionManager).executeWithoutResult(status -> {
            firstSide.run();
            second.set(otherSide.submit(secondSide));
            awaitFinishedOrBlockedOnLock(second.get());
        });
        return second.get().get(COLLISION_TIMEOUT.toSeconds(), TimeUnit.SECONDS);
    }

    private void awaitFinishedOrBlockedOnLock(Future<?> task) {
        long deadline = System.nanoTime() + COLLISION_TIMEOUT.toNanos();
        while (!task.isDone() && !someSessionWaitsForLock()) {
            if (System.nanoTime() > deadline) {
                throw new AssertionError("Luồng thứ hai không tới được điểm va chạm trong " + COLLISION_TIMEOUT);
            }
            try {
                Thread.sleep(LOCK_POLL_INTERVAL.toMillis());
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new IllegalStateException(e);
            }
        }
    }

    private boolean someSessionWaitsForLock() {
        return Boolean.TRUE.equals(jdbc.queryForObject("""
                select exists (
                    select 1 from pg_locks l
                    join pg_stat_activity a on a.pid = l.pid
                    where not l.granted and a.datname = current_database())
                """, Boolean.class));
    }

    private static ArgumentMatcher<Object> isRecalledEventOf(String messageId) {
        return payload -> payload instanceof Map<?, ?> event
                && "message.recalled".equals(event.get("type"))
                && messageId.equals(event.get("messageId"));
    }
}
