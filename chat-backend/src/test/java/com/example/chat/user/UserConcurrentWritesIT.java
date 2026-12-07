package com.example.chat.user;

import com.example.chat.auth.AuthDtos;
import com.example.chat.auth.AuthService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.common.ApiException;
import com.example.chat.common.SimultaneousCalls;
import com.example.chat.common.SimultaneousCalls.Outcome;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Instant;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Ghi đồng thời vào bảng {@code users} — hai lỗi tranh chấp tìm ra khi rà soát DB
 * 2026-09-26 (P1, P5). Mỗi test tái hiện đúng kịch bản đã làm hỏng dữ liệu.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Ghi đồng thời vào bảng users (UserConcurrentWritesIT)")
class UserConcurrentWritesIT {

    /** Đủ nhiều vòng để trước khi sửa, gần như chắc chắn có vòng va nhau. */
    private static final int RACE_ROUNDS = 10;

    @Autowired private UserRepository userRepository;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AuthService authService;
    @Autowired private PlatformTransactionManager transactionManager;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "ucw");
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Nested
    @DisplayName("Cập nhật song song không ghi đè cột của nhau")
    class ConcurrentUpdates {

        @Test
        // P1: Hibernate từng UPDATE mọi cột → lưu hồ sơ ghi deactivated_at/sessions_valid_from cũ đè lên
        @DisplayName("Admin khoá tài khoản trong lúc người dùng đang lưu hồ sơ → khoá và mốc thu hồi phiên vẫn còn")
        void updateProfile_whileAccountIsLocked_keepsLockAndSessionRevocation() throws Exception {
            // given — lượt lưu hồ sơ đã đọc dòng user (lúc chưa bị khoá) và đang giữ transaction
            String userId = users.create("lockme");
            var profileRead = new CountDownLatch(1);
            var lockCommitted = new CountDownLatch(1);
            ExecutorService profileThread = Executors.newSingleThreadExecutor();
            var profileSave = profileThread.submit(() -> new TransactionTemplate(transactionManager)
                    .executeWithoutResult(status -> {
                        userJpa.findById(userId).orElseThrow();
                        profileRead.countDown();
                        awaitQuietly(lockCommitted);
                        userRepository.updateProfile(userId, "Tên mới", null, null, null);
                    }));
            assertThat(profileRead.await(10, TimeUnit.SECONDS)).isTrue();

            // when — admin khoá + thu hồi phiên và commit TRƯỚC khi lượt lưu hồ sơ ghi xuống
            userRepository.updateDeactivatedAt(userId, Instant.now());
            userRepository.revokeSessions(userId, SessionRevocationReason.ACCOUNT_DEACTIVATED);
            lockCommitted.countDown();
            profileSave.get(20, TimeUnit.SECONDS);
            profileThread.shutdown();

            // then
            var saved = userJpa.findById(userId).orElseThrow();
            assertThat(saved.getDisplayName()).as("hồ sơ vẫn được lưu").isEqualTo("Tên mới");
            assertThat(saved.getDeactivatedAt()).as("khoá tài khoản không bị hoàn tác").isNotNull();
            assertThat(saved.getSessionsValidFrom()).as("mốc thu hồi phiên không bị hoàn tác").isNotNull();
        }
    }

    @Nested
    @DisplayName("Username duy nhất không phân biệt hoa thường")
    class UsernameUniqueness {

        @Test
        // P5: kiểm tra-rồi-chèn ở tầng ứng dụng để lọt cả hai lượt; sau đó login ném IncorrectResultSize
        @DisplayName("Đăng ký 'ABC' và 'abc' cùng lúc → đúng một lượt thành công, lượt còn lại 409 CONFLICT")
        void register_sameUsernameDifferentCaseConcurrently_exactlyOneSucceeds() {
            for (int round = 0; round < RACE_ROUNDS; round++) {
                // given
                String lowerCase = users.username("race" + round);
                String upperCase = lowerCase.toUpperCase();

                // when
                var outcomes = SimultaneousCalls.run(
                        () -> authService.register(new AuthDtos.RegisterRequest(upperCase, "password123", null)),
                        () -> authService.register(new AuthDtos.RegisterRequest(lowerCase, "password123", null)));

                // then
                String roundLabel = "vòng " + round;
                assertThat(outcomes).filteredOn(Outcome::succeeded)
                        .as("%s: đúng một lượt đăng ký thành công", roundLabel)
                        .hasSize(1);
                assertThat(outcomes).filteredOn(outcome -> !outcome.succeeded())
                        .singleElement()
                        .satisfies(failed -> assertThat(failed.error())
                                .as("%s: lượt thua nhận 409 như khi username đã tồn tại", roundLabel)
                                .isInstanceOfSatisfying(ApiException.class,
                                        e -> assertThat(e.getStatus()).isEqualTo(HttpStatus.CONFLICT)));
            }
        }

        @Test
        @DisplayName("Chèn thẳng username chỉ khác hoa thường vào DB → bị ràng buộc unique chặn")
        void insert_usernameDifferingOnlyInCase_rejectedByDatabase() {
            // given
            users.create("dup");
            String sameNameUpperCase = users.username("dup").toUpperCase();

            // when / then — bất biến nằm ở DB, không phụ thuộc lớp ứng dụng
            assertThatThrownBy(() -> jdbc.update(
                    "insert into users (id, username, password_hash, display_name) values (?, ?, 'x', 'x')",
                    "u_dupupper", sameNameUpperCase))
                    .isInstanceOf(DataIntegrityViolationException.class);
        }
    }

    private static void awaitQuietly(CountDownLatch latch) {
        try {
            latch.await(10, TimeUnit.SECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
