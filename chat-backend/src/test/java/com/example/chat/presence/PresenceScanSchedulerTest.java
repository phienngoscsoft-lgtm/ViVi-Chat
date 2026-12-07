package com.example.chat.presence;

import com.example.chat.centrifugo.CentrifugoClient;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Set;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

@DisplayName("PresenceScanScheduler — quét người đang mở ứng dụng (feature 036)")
class PresenceScanSchedulerTest {

    private static final String AN = "u_an";

    private PresenceScanScheduler schedulerWith(CentrifugoClient client, UserPresenceRegistry registry) {
        return new PresenceScanScheduler(client, registry, new PresenceProperties(20_000, 60, 30, 200, 60));
    }

    @Nested
    @DisplayName("Một lượt quét")
    class MotLuotQuet {

        @Test
        @DisplayName("Centrifugo trả về danh sách → ghi mốc cho từng người")
        void shouldRecordTimestamps_whenScanSucceeds() {
            var registry = new UserPresenceRegistry();
            var client = mock(CentrifugoClient.class);
            when(client.onlineUserIds()).thenReturn(Mono.just(Set.of(AN)));

            schedulerWith(client, registry).scanOnlineUsers();

            assertThat(registry.lastActiveAt(AN)).isNotNull();
        }

        @Test
        @DisplayName("Centrifugo lỗi → giữ nguyên dữ liệu cũ, KHÔNG xoá trắng")
        void shouldKeepExistingData_whenCentrifugoFails() {
            // FR-026 / SC-009: máy chủ realtime ốm không được làm mọi người
            // đột ngột hiện là đã rời đi
            var registry = new UserPresenceRegistry();
            Instant mocCu = Instant.now().minusSeconds(10);
            registry.markOnline(Set.of(AN), mocCu);

            var client = mock(CentrifugoClient.class);
            when(client.onlineUserIds()).thenReturn(Mono.error(new IllegalStateException("Centrifugo chết")));

            schedulerWith(client, registry).scanOnlineUsers();

            assertThat(registry.lastActiveAt(AN))
                    .as("một lượt quét hỏng chỉ là không cập nhật, không phải xoá")
                    .isEqualTo(mocCu);
        }
    }
}
