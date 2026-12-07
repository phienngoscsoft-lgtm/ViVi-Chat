package com.example.chat.health;

import com.example.chat.centrifugo.CentrifugoClient;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.jdbc.core.JdbcTemplate;
import reactor.core.publisher.Mono;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.atMostOnce;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Endpoint sức khoẻ là căn cứ để ứng dụng khách kết luận "lỗi do máy chủ" hay
 * "lỗi do mạng của tôi", nên kết quả nó báo phải phản ánh đúng từng thành phần.
 */
@DisplayName("Tự kiểm tra sức khoẻ máy chủ")
class ServerHealthServiceTest {

    private JdbcTemplate jdbcTemplate;
    private CentrifugoClient centrifugoClient;
    private ServerHealthService healthService;

    @BeforeEach
    void setUp() {
        jdbcTemplate = mock(JdbcTemplate.class);
        centrifugoClient = mock(CentrifugoClient.class);
        healthService = new ServerHealthService(jdbcTemplate, centrifugoClient);
    }

    private void givenDatabaseUp() {
        when(jdbcTemplate.queryForObject(anyString(), eq(Integer.class))).thenReturn(1);
    }

    private void givenDatabaseDown() {
        when(jdbcTemplate.queryForObject(anyString(), eq(Integer.class)))
                .thenThrow(new DataAccessResourceFailureException("connection pool exhausted"));
    }

    private void givenRealtime(boolean reachable) {
        when(centrifugoClient.isReachable()).thenReturn(Mono.just(reachable));
    }

    @Nested
    @DisplayName("Kết luận tổng thể")
    class OverallStatus {

        @Test
        @DisplayName("Mọi thành phần tốt → UP và cả hai thành phần đều UP")
        void allComponentsHealthy_reportsUp() {
            givenDatabaseUp();
            givenRealtime(true);

            var health = healthService.currentHealth();

            assertThat(health.status()).isEqualTo(ServerHealthResponse.UP);
            assertThat(health.components())
                    .containsEntry(ServerHealthResponse.COMPONENT_DATABASE, ServerHealthResponse.UP)
                    .containsEntry(ServerHealthResponse.COMPONENT_REALTIME, ServerHealthResponse.UP);
        }

        @Test
        @DisplayName("Cơ sở dữ liệu không phản hồi → DEGRADED, database DOWN (lỗi thuộc phía máy chủ)")
        void databaseDown_reportsDegraded() {
            givenDatabaseDown();
            givenRealtime(true);

            var health = healthService.currentHealth();

            assertThat(health.status()).isEqualTo(ServerHealthResponse.DEGRADED);
            assertThat(health.components())
                    .containsEntry(ServerHealthResponse.COMPONENT_DATABASE, ServerHealthResponse.DOWN);
        }

        @Test
        @DisplayName("Máy chủ realtime không phản hồi → DEGRADED, realtime DOWN")
        void realtimeDown_reportsDegraded() {
            givenDatabaseUp();
            givenRealtime(false);

            var health = healthService.currentHealth();

            assertThat(health.status()).isEqualTo(ServerHealthResponse.DEGRADED);
            assertThat(health.components())
                    .containsEntry(ServerHealthResponse.COMPONENT_REALTIME, ServerHealthResponse.DOWN);
        }

        @Test
        @DisplayName("Lời gọi Centrifugo ném ngoại lệ → coi như realtime DOWN, không làm hỏng cả phản hồi")
        void realtimeThrows_isTreatedAsDown() {
            givenDatabaseUp();
            when(centrifugoClient.isReachable())
                    .thenReturn(Mono.error(new IllegalStateException("centrifugo unreachable")));

            var health = healthService.currentHealth();

            assertThat(health.status()).isEqualTo(ServerHealthResponse.DEGRADED);
            assertThat(health.components())
                    .containsEntry(ServerHealthResponse.COMPONENT_REALTIME, ServerHealthResponse.DOWN);
        }
    }

    @Nested
    @DisplayName("Giữ kết quả tạm thời")
    class Caching {

        @Test
        @DisplayName("Nhiều máy khách hỏi liên tiếp → chỉ đo thật một lần, không dội vào DB và Centrifugo")
        void repeatedCalls_measureOnce() {
            givenDatabaseUp();
            givenRealtime(true);

            for (int i = 0; i < 20; i++) {
                healthService.currentHealth();
            }

            verify(jdbcTemplate, times(1)).queryForObject(anyString(), eq(Integer.class));
            verify(centrifugoClient, atMostOnce()).isReachable();
        }

        @Test
        @DisplayName("Lần hỏi đầu tiên luôn đo thật (chưa có gì trong bộ nhớ tạm)")
        void firstCall_measures() {
            givenDatabaseUp();
            givenRealtime(true);

            healthService.currentHealth();

            verify(centrifugoClient, times(1)).isReachable();
        }
    }
}
