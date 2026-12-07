package com.example.chat.chat.typing;

import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Instant;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Feature 004 — Unit test cho {@link TypingRateLimiter}. Không khởi động Spring
 * context; bucket được khởi tạo trực tiếp với {@link AppProperties} mặc định.
 */
class TypingRateLimiterTest {

    private TypingRateLimiter limiter;

    @BeforeEach
    void setUp() {
        var props = new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 60, 30, 5),
                new AppProperties.Cors(List.of()),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                null,
                new AppProperties.ReadReceipts(50)
        );
        limiter = new TypingRateLimiter(props);
    }

    @Nested
    @DisplayName("tryAcquire — cửa sổ debounce 2 giây")
    class TryAcquire {

        @Test
        @DisplayName("Lần đầu acquire → trả true")
        void firstAcquire_returnsTrue() {
            // FR-002 — publish lần đầu luôn được phép
            var now = Instant.parse("2026-05-18T10:00:00Z");

            boolean accepted = limiter.tryAcquire("u1", "u1_u2", now);

            assertThat(accepted).isTrue();
        }

        @Test
        @DisplayName("Acquire lần 2 trong cửa sổ 2s → trả false, không cập nhật mốc")
        void secondAcquireWithinWindow_returnsFalse() {
            var t0 = Instant.parse("2026-05-18T10:00:00Z");
            limiter.tryAcquire("u1", "u1_u2", t0);

            // 1.5s sau — vẫn trong cửa sổ
            boolean accepted = limiter.tryAcquire("u1", "u1_u2", t0.plusMillis(1_500));

            assertThat(accepted).isFalse();
        }

        @Test
        @DisplayName("Acquire lần 2 sau 2.1s → trả true (qua cửa sổ)")
        void secondAcquireAfterWindow_returnsTrue() {
            var t0 = Instant.parse("2026-05-18T10:00:00Z");
            limiter.tryAcquire("u1", "u1_u2", t0);

            boolean accepted = limiter.tryAcquire("u1", "u1_u2", t0.plusMillis(2_100));

            assertThat(accepted).isTrue();
        }

        @Test
        @DisplayName("Hai user khác nhau cùng DM → hai bucket độc lập, không chặn nhau")
        void twoUsersSameDm_independentBuckets() {
            // FR-002 — quota mỗi (user, dmKey) riêng. A spam không ảnh hưởng B.
            var now = Instant.parse("2026-05-18T10:00:00Z");
            limiter.tryAcquire("alice", "alice_bob", now);

            boolean bobAccepted = limiter.tryAcquire("bob", "alice_bob", now);

            assertThat(bobAccepted).isTrue();
        }

        @Test
        @DisplayName("Cùng user, hai DM khác → hai bucket độc lập")
        void sameUserDifferentDms_independentBuckets() {
            var now = Instant.parse("2026-05-18T10:00:00Z");
            limiter.tryAcquire("alice", "alice_bob", now);

            boolean withCarol = limiter.tryAcquire("alice", "alice_carol", now);

            assertThat(withCarol).isTrue();
        }
    }

    @Nested
    @DisplayName("cleanup — janitor xoá entry stale")
    class Cleanup {

        @Test
        @DisplayName("Entry > 60s bị xoá; entry mới giữ lại")
        void janitor_removesStaleEntries() {
            var oldTs = Instant.parse("2026-05-18T10:00:00Z");
            var freshTs = Instant.parse("2026-05-18T10:01:30Z"); // > 60s từ oldTs
            limiter.tryAcquire("alice", "alice_bob", oldTs);
            limiter.tryAcquire("carol", "carol_dan", freshTs);
            assertThat(limiter.size()).isEqualTo(2);

            // janitor chạy 90s sau oldTs → chỉ entry của carol còn lại
            limiter.cleanup(oldTs.plusSeconds(90));

            assertThat(limiter.size()).isEqualTo(1);
        }

        @Test
        @DisplayName("Không có entry stale → cleanup không thay đổi size")
        void janitor_noStaleEntries_noChange() {
            var now = Instant.parse("2026-05-18T10:00:00Z");
            limiter.tryAcquire("alice", "alice_bob", now);

            limiter.cleanup(now.plusSeconds(30));

            assertThat(limiter.size()).isEqualTo(1);
        }
    }
}
