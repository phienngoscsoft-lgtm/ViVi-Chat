package com.example.chat.chat.mydocuments;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;

import java.time.Instant;
import java.util.ArrayList;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Feature 030 — Cấp phát kho cá nhân.
 *
 * <p>Bất biến "mỗi người đúng một kho" (FR-001) hỏng âm thầm chứ không báo lỗi:
 * hai kho song song thì nội dung lưu ở kho này không thấy ở kho kia, và người
 * dùng chỉ phát hiện khi đã mất dữ liệu. Nên nó có test riêng.
 */
@SpringBootTest
@ActiveProfiles("test")
class MyDocumentsProvisioningServiceTest {

    @Autowired private MyDocumentsProvisioningService provisioningService;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private UserJpaRepository userJpa;

    private String userId;

    @BeforeEach
    void setUp() {
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        userJpa.save(new UserEntity(id, "alice",
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                "Alice", Instant.now()));
        userId = id;
    }

    @Test
    // FR-002: kho tạo lazy ở lần cần đến đầu tiên, đúng một thành viên là chính chủ
    @DisplayName("Lần gọi đầu → tạo kho type=self với đúng một thành viên là chủ kho")
    void shouldCreateStoreWithSingleMember_whenCalledFirstTime() {
        var store = provisioningService.getOrCreate(userId);

        assertThat(store.getType()).isEqualTo(ConversationEntity.TYPE_SELF);
        assertThat(store.getOwnerId()).isEqualTo(userId);
        assertThat(store.getDmKey()).isEqualTo("self:" + userId);
        assertThat(memberRepo.findAll().stream()
                .filter(m -> store.getId().equals(m.getConversationId())))
                .as("kho chỉ có duy nhất chủ sở hữu")
                .hasSize(1);
    }

    @Test
    // FR-001: gọi lại luôn trả cùng kho
    @DisplayName("Gọi lại lần hai → trả đúng kho cũ, không tạo thêm")
    void shouldReturnSameStore_whenCalledAgain() {
        var first = provisioningService.getOrCreate(userId);
        var second = provisioningService.getOrCreate(userId);

        assertThat(second.getId()).isEqualTo(first.getId());
        assertThat(selfStores()).hasSize(1);
    }

    @Test
    // SC-006: khởi tạo đồng thời từ 3 thiết bị vẫn chỉ ra một kho
    @DisplayName("Ba luồng cùng khởi tạo một lúc → vẫn đúng một kho, mọi luồng nhận cùng id")
    void shouldCreateExactlyOneStore_whenThreeThreadsRaceToCreate() throws Exception {
        // given — 3 luồng chờ sẵn ở vạch xuất phát để va nhau thật, không tuần tự hoá
        int threadCount = 3;
        var startLine = new CountDownLatch(1);
        var finishLine = new CountDownLatch(threadCount);
        var storeIds = java.util.Collections.synchronizedList(new ArrayList<String>());
        ExecutorService pool = Executors.newFixedThreadPool(threadCount);

        // when
        for (int i = 0; i < threadCount; i++) {
            pool.submit(() -> {
                try {
                    startLine.await();
                    storeIds.add(provisioningService.getOrCreate(userId).getId());
                } catch (Exception ignored) {
                    // Luồng thua cuộc đua mà không tự phục hồi được sẽ lộ ra ở
                    // assertion "đủ 3 kết quả" bên dưới.
                } finally {
                    finishLine.countDown();
                }
            });
        }
        startLine.countDown();
        boolean finished = finishLine.await(20, TimeUnit.SECONDS);
        pool.shutdownNow();

        // then
        assertThat(finished).as("cả 3 luồng phải kết thúc trong 20s").isTrue();
        assertThat(selfStores()).as("chỉ một kho được tạo").hasSize(1);
        assertThat(storeIds).as("cả 3 luồng đều nhận được kho").hasSize(threadCount);
        assertThat(storeIds).as("và đó là cùng một kho").containsOnly(storeIds.get(0));
    }

    private java.util.List<ConversationEntity> selfStores() {
        return conversationRepo.findAll().stream()
                .filter(ConversationEntity::isSelf)
                .toList();
    }
}
