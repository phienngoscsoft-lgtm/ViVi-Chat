package com.example.chat.presence;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("UserPresenceRegistry — sổ ghi lần cuối còn hoạt động (feature 036)")
class UserPresenceRegistryTest {

    private final UserPresenceRegistry registry = new UserPresenceRegistry();

    private static final String AN = "u_an";
    private static final String BINH = "u_binh";

    @Nested
    @DisplayName("Ghi nhận đang hoạt động")
    class MarkOnline {

        @Test
        @DisplayName("Người trong tập quét → ghi đúng mốc thời gian")
        void shouldRecordTimestamp_whenUserIsInScan() {
            Instant scanTime = Instant.parse("2026-09-22T09:00:00Z");

            registry.markOnline(Set.of(AN), scanTime);

            assertThat(registry.lastActiveAt(AN)).isEqualTo(scanTime);
        }

        @Test
        @DisplayName("Người chưa từng được ghi nhận → trả null, không bịa mốc")
        void shouldReturnNull_whenUserNeverSeen() {
            // FR-009: không có dữ liệu thì phải nói là không có, không dựng mốc giả
            assertThat(registry.lastActiveAt("u_chua_tung_thay")).isNull();
        }

        @Test
        @DisplayName("Lượt quét sau không còn thấy một người → KHÔNG xoá mốc của người đó")
        void shouldKeepTimestamp_whenUserMissingFromLaterScan() {
            // FR-026: Centrifugo trả thiếu không được phép biến cả hệ thống thành "đã rời đi"
            Instant firstScan = Instant.parse("2026-09-22T09:00:00Z");
            registry.markOnline(Set.of(AN, BINH), firstScan);

            registry.markOnline(Set.of(AN), firstScan.plusSeconds(20));

            assertThat(registry.lastActiveAt(BINH))
                    .as("mốc của người vắng mặt phải còn nguyên để tự trôi ra khỏi khoảng ân hạn")
                    .isEqualTo(firstScan);
        }

        @Test
        @DisplayName("Hai lượt quét về đích sai thứ tự → mốc không bị kéo lùi")
        void shouldNotMoveTimestampBackwards_whenScansArriveOutOfOrder() {
            Instant later = Instant.parse("2026-09-22T09:00:20Z");
            Instant earlier = Instant.parse("2026-09-22T09:00:00Z");
            registry.markOnline(Set.of(AN), later);

            registry.markOnline(Set.of(AN), earlier);

            assertThat(registry.lastActiveAt(AN)).isEqualTo(later);
        }

        @Test
        @DisplayName("Tập quét rỗng → không đụng gì tới dữ liệu đang có")
        void shouldLeaveDataUntouched_whenScanReturnsNobody() {
            Instant scanTime = Instant.parse("2026-09-22T09:00:00Z");
            registry.markOnline(Set.of(AN), scanTime);

            registry.markOnline(Set.of(), scanTime.plusSeconds(20));

            assertThat(registry.lastActiveAt(AN)).isEqualTo(scanTime);
        }
    }

    @Nested
    @DisplayName("Dọn mục cũ")
    class Evict {

        @Test
        @DisplayName("Mốc cũ hơn ngưỡng → bị xoá khỏi bộ nhớ")
        void shouldRemoveEntry_whenOlderThanThreshold() {
            Instant longAgo = Instant.parse("2026-08-01T09:00:00Z");
            registry.markOnline(Set.of(AN), longAgo);

            registry.evictOlderThan(longAgo.plus(Duration.ofDays(1)));

            assertThat(registry.lastActiveAt(AN)).isNull();
            assertThat(registry.size()).isZero();
        }

        @Test
        @DisplayName("Mốc còn trong ngưỡng → giữ nguyên")
        void shouldKeepEntry_whenWithinThreshold() {
            Instant recent = Instant.parse("2026-09-22T09:00:00Z");
            registry.markOnline(Set.of(AN), recent);

            registry.evictOlderThan(recent.minus(Duration.ofDays(30)));

            assertThat(registry.lastActiveAt(AN)).isEqualTo(recent);
        }
    }
}
