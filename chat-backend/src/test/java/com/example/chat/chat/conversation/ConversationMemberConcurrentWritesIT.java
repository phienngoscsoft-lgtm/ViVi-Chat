package com.example.chat.chat.conversation;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.preferences.ConversationPreferencesService;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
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
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Dòng {@code conversation_members} bị nhiều luồng ghi từng cột riêng (mốc đọc,
 * ghim, tắt tiếng, thẻ, xoá lịch sử). Rà soát DB 2026-09-26 (P2): mỗi lần
 * {@code markAsRead} từng ghi lại MỌI cột, nên xoá mất thay đổi vừa commit ở cột khác.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Ghi đồng thời vào conversation_members (ConversationMemberConcurrentWritesIT)")
class ConversationMemberConcurrentWritesIT {

    @Autowired private ConversationsService conversationsService;
    @Autowired private ConversationPreferencesService preferencesService;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private MessageRepository messageRepo;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private PlatformTransactionManager transactionManager;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "cmw");
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    // P2: markAsRead từng UPDATE cả pinned_at bằng giá trị cũ nó đọc được
    @DisplayName("Đánh dấu đã đọc trong lúc người dùng ghim hội thoại ở thiết bị khác → ghim vẫn còn")
    void markAsRead_whileConversationIsPinnedElsewhere_keepsPin() throws Exception {
        // given — DM có một tin chưa đọc; lượt markAsRead đã đọc dòng member (lúc chưa ghim)
        String viewerId = users.create("viewer");
        String peerId = users.create("peer");
        String conversationId = dmProvisioning.getOrCreate(viewerId, peerId).getId();
        messageRepo.jdbcSave(new MessageEntity("m_" + UlidCreator.nextUlid(), conversationId,
                peerId, null, "text", "xin chào", Instant.now()));

        var memberKey = new ConversationMemberEntity.Key(conversationId, viewerId);
        var memberRead = new CountDownLatch(1);
        var pinCommitted = new CountDownLatch(1);
        ExecutorService readerThread = Executors.newSingleThreadExecutor();
        var markRead = readerThread.submit(() -> new TransactionTemplate(transactionManager)
                .executeWithoutResult(status -> {
                    memberRepo.findById(memberKey).orElseThrow();
                    memberRead.countDown();
                    awaitQuietly(pinCommitted);
                    conversationsService.markAsRead(viewerId, conversationId, null);
                }));
        assertThat(memberRead.await(10, TimeUnit.SECONDS)).isTrue();

        // when — ghim commit TRƯỚC khi markAsRead ghi xuống
        preferencesService.setPin(viewerId, conversationId, true);
        pinCommitted.countDown();
        markRead.get(20, TimeUnit.SECONDS);
        readerThread.shutdown();

        // then
        var member = memberRepo.findById(memberKey).orElseThrow();
        assertThat(member.getLastReadAt()).as("mốc đọc vẫn được cập nhật").isNotNull();
        assertThat(member.getPinnedAt()).as("ghim không bị markAsRead xoá mất").isNotNull();
    }

    @Test
    // Mốc đọc "chỉ tiến" từng là kiểm-trong-Java rồi ghi: lượt đọc tin cũ đã đọc mốc
    // trước khi lượt đọc tin mới commit, rồi vẫn ghi đè mốc về tin cũ
    @DisplayName("Hai thiết bị đánh dấu đã đọc lệch nhau, lượt đọc tin cũ ghi sau → mốc đọc vẫn ở tin mới hơn")
    void markAsRead_olderMessageCommittedAfterNewer_keepsNewerReadMark() throws Exception {
        // given — hai tin chưa đọc; lượt đánh dấu tin cũ đã đọc dòng member (lúc chưa có mốc)
        String viewerId = users.create("viewer");
        String peerId = users.create("peer");
        String conversationId = dmProvisioning.getOrCreate(viewerId, peerId).getId();
        Instant now = Instant.now();
        String olderMessageId = savePeerMessage(conversationId, peerId, now.minusSeconds(60));
        String newerMessageId = savePeerMessage(conversationId, peerId, now);

        var memberKey = new ConversationMemberEntity.Key(conversationId, viewerId);
        var memberRead = new CountDownLatch(1);
        var newerCommitted = new CountDownLatch(1);
        ExecutorService staleDevice = Executors.newSingleThreadExecutor();
        var markOlder = staleDevice.submit(() -> new TransactionTemplate(transactionManager)
                .executeWithoutResult(status -> {
                    memberRepo.findById(memberKey).orElseThrow();
                    memberRead.countDown();
                    awaitQuietly(newerCommitted);
                    conversationsService.markAsRead(viewerId, conversationId, olderMessageId);
                }));
        assertThat(memberRead.await(10, TimeUnit.SECONDS)).isTrue();

        // when — thiết bị kia đánh dấu tin mới hơn và commit trước
        conversationsService.markAsRead(viewerId, conversationId, newerMessageId);
        newerCommitted.countDown();
        markOlder.get(20, TimeUnit.SECONDS);
        staleDevice.shutdown();

        // then
        assertThat(memberRepo.findById(memberKey).orElseThrow().getLastReadMessageId())
                .as("mốc đọc không bị lùi về tin cũ — badge chưa đọc không hiện lại")
                .isEqualTo(newerMessageId);
    }

    private String savePeerMessage(String conversationId, String peerId, Instant createdAt) {
        String messageId = "m_" + UlidCreator.nextUlid();
        messageRepo.jdbcSave(new MessageEntity(messageId, conversationId,
                peerId, null, "text", "xin chào", createdAt));
        return messageId;
    }

    private static void awaitQuietly(CountDownLatch latch) {
        try {
            latch.await(10, TimeUnit.SECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
