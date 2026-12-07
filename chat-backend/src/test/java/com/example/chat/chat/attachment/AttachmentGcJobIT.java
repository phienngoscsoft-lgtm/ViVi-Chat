package com.example.chat.chat.attachment;

import com.example.chat.centrifugo.CentrifugoClient;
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

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;

/**
 * Job dọn tệp mồ côi chạy đúng lúc người dùng gửi chính tệp đó. Rà soát DB 2026-09-26:
 * job đọc danh sách PENDING, xoá object, rồi ghi DELETED — không khoá gì, nên tệp vừa
 * gắn vào tin bị xoá khỏi storage và tin trỏ vào tệp không còn.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Dọn tệp mồ côi khi đang có người gửi đúng tệp đó (AttachmentGcJobIT)")
class AttachmentGcJobIT {

    @Autowired private AttachmentGcJob gcJob;
    @Autowired private AttachmentService attachmentService;
    @Autowired private AttachmentRepository attachmentRepo;
    @Autowired private PlatformTransactionManager transactionManager;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private StorageClient storage;
    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "agc");
    }

    @AfterEach
    void tearDown() {
        jdbc.update("delete from attachments where uploader_id in (select id from users where starts_with(lower(username), ?))",
                users.username("").toLowerCase());
        users.deleteAll();
    }

    @Test
    @DisplayName("Tệp mồ côi đang được gắn vào tin (transaction gửi tin chưa commit) → job không xoá object, tệp giữ ATTACHED")
    void cleanup_whileSameFileIsBeingAttached_leavesFileAttached() throws Exception {
        // given — tệp PENDING đã quá hạn mồ côi; lượt gửi tin đã gắn nó nhưng chưa commit
        String uploaderId = users.create("uploader");
        String attachmentId = "att_" + UlidCreator.nextUlid();
        String objectKey = "img/2026/09/" + attachmentId + ".png";
        attachmentRepo.save(new AttachmentEntity(attachmentId, uploaderId, objectKey, "image/png", 10L,
                "anh.png", 1, 1, null, true, Instant.now().minus(48, ChronoUnit.HOURS)));

        var attached = new CountDownLatch(1);
        var gcStarted = new CountDownLatch(1);
        ExecutorService sender = Executors.newSingleThreadExecutor();
        Future<?> sendMessage = sender.submit(() -> new TransactionTemplate(transactionManager)
                .executeWithoutResult(status -> {
                    attachmentService.verifyAndAttach(attachmentId, uploaderId);
                    attached.countDown();
                    awaitQuietly(gcStarted);
                    sleepQuietly(300); // cho job kịp chạm tới tệp này trước khi gửi tin commit
                }));
        assertThat(attached.await(10, TimeUnit.SECONDS)).isTrue();

        // when
        ExecutorService janitor = Executors.newSingleThreadExecutor();
        Future<?> cleanup = janitor.submit(gcJob::cleanup);
        gcStarted.countDown();
        sendMessage.get(20, TimeUnit.SECONDS);
        cleanup.get(20, TimeUnit.SECONDS);
        sender.shutdown();
        janitor.shutdown();

        // then
        verify(storage, never()).delete(objectKey);
        assertThat(attachmentRepo.findById(attachmentId).orElseThrow().getStatus())
                .as("tin đã gửi vẫn trỏ vào tệp còn sống")
                .isEqualTo(AttachmentEntity.Status.ATTACHED);
    }

    private static void awaitQuietly(CountDownLatch latch) {
        try {
            latch.await(10, TimeUnit.SECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    private static void sleepQuietly(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
