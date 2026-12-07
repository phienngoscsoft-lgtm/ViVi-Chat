package com.example.chat.chat.attachment;

import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.io.IOException;
import java.net.ServerSocket;
import java.net.Socket;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.CopyOnWriteArrayList;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Lệnh nhỏ tới storage (HEAD, đọc phần đầu, xoá) chạy TRONG transaction. Rà soát DB
 * 2026-09-26: không có trần thì MinIO treo giữ connection DB tới ~90s (mặc định SDK
 * 30s đọc × 3 lần thử) — vài lượt gửi tệp là cạn pool, cả app treo theo.
 *
 * <p>"MinIO" ở đây là một socket nhận kết nối rồi im lặng mãi mãi.
 */
@DisplayName("Trần thời gian lệnh nhỏ tới storage (MinioStorageClientProbeTimeoutTest)")
class MinioStorageClientProbeTimeoutTest {

    private static final int PROBE_TIMEOUT_SECONDS = 1;
    /** Rộng hơn trần nhiều để máy CI chậm không làm test chập chờn, vẫn xa mức ~90s cũ. */
    private static final Duration MUST_GIVE_UP_WITHIN = Duration.ofSeconds(10);

    private ServerSocket silentStorage;
    private final List<Socket> heldConnections = new CopyOnWriteArrayList<>();
    private MinioStorageClient client;

    @BeforeEach
    void startSilentStorage() throws IOException {
        silentStorage = new ServerSocket(0);
        Thread acceptor = new Thread(() -> {
            while (!silentStorage.isClosed()) {
                try {
                    heldConnections.add(silentStorage.accept());
                } catch (IOException closed) {
                    return;
                }
            }
        });
        acceptor.setDaemon(true);
        acceptor.start();
        client = new MinioStorageClient(propsPointingAt("http://127.0.0.1:" + silentStorage.getLocalPort()));
    }

    @AfterEach
    void stopSilentStorage() throws IOException {
        silentStorage.close();
        for (Socket connection : heldConnections) {
            connection.close();
        }
    }

    @Test
    @DisplayName("Storage không trả lời HEAD → bỏ cuộc sau trần cấu hình, không treo ~90s")
    void headObjectSize_storageNeverAnswers_givesUpAtProbeTimeout() {
        long startedAt = System.nanoTime();

        assertThatThrownBy(() -> client.headObjectSize("img/2026/09/treo.png")).isInstanceOf(RuntimeException.class);

        assertThat(Duration.ofNanos(System.nanoTime() - startedAt)).isLessThan(MUST_GIVE_UP_WITHIN);
    }

    @Test
    @DisplayName("Storage không trả lời lệnh đọc phần đầu tệp → bỏ cuộc sau trần cấu hình")
    void readFirstBytes_storageNeverAnswers_givesUpAtProbeTimeout() {
        long startedAt = System.nanoTime();

        assertThatThrownBy(() -> client.readFirstBytes("img/2026/09/treo.png", 16 * 1024))
                .isInstanceOf(RuntimeException.class);

        assertThat(Duration.ofNanos(System.nanoTime() - startedAt)).isLessThan(MUST_GIVE_UP_WITHIN);
    }

    @Test
    // Trước đây delete nuốt mọi lỗi: job dọn tệp tưởng đã xoá, ghi DELETED, object nằm lại mãi
    @DisplayName("Storage không trả lời lệnh xoá → ném lỗi sau trần cấu hình, không nuốt lỗi")
    void delete_storageNeverAnswers_throwsAtTimeoutInsteadOfSwallowing() {
        long startedAt = System.nanoTime();

        assertThatThrownBy(() -> client.delete("img/2026/09/treo.png"))
                .as("bên gọi phải biết để giữ trạng thái và thử lại")
                .isInstanceOf(RuntimeException.class);

        assertThat(Duration.ofNanos(System.nanoTime() - startedAt)).isLessThan(MUST_GIVE_UP_WITHIN);
    }

    private static AppProperties propsPointingAt(String endpoint) {
        var storageCfg = new AppProperties.Storage(
                endpoint, "us-east-1", "chat-attachments",
                "minioadmin", "minioadmin",
                endpoint + "/chat-attachments",
                10, 25, 50, 10, 15, PROBE_TIMEOUT_SECONDS);
        return new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 60, 30, 5),
                new AppProperties.Cors(List.of()),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                storageCfg,
                new AppProperties.ReadReceipts(50));
    }
}
