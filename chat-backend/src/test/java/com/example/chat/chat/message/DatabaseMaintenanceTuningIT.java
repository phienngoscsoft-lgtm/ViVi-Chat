package com.example.chat.chat.message;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.time.YearMonth;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Ngưỡng autovacuum là loại cấu hình không bao giờ báo lỗi khi mất: hệ thống vẫn chạy
 * đúng, chỉ chậm dần sau vài tháng. Test này là chỗ duy nhất phát hiện được việc đó —
 * nó đọc thẳng reloptions trong pg_class sau khi Flyway chạy xong.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Cấu hình bảo trì Postgres — ngưỡng autovacuum")
class DatabaseMaintenanceTuningIT {

    /** Tháng đủ xa để chắc chắn chưa phân vùng nào tồn tại, kể cả khi chạy lại nhiều lần. */
    private static final YearMonth FAR_FUTURE_MONTH = YearMonth.of(2031, 5);
    private static final String FAR_FUTURE_PARTITION = "messages_y2031m05";

    @Autowired
    private JdbcTemplate jdbcTemplate;

    @Autowired
    private MessagePartitionScheduler partitionScheduler;

    private List<String> reloptionsOf(String tableName) {
        String[] options = jdbcTemplate.queryForObject(
                "SELECT reloptions FROM pg_class WHERE relname = ?",
                (rs, rowNum) -> (String[]) rs.getArray(1).getArray(),
                tableName);
        return options == null ? List.of() : List.of(options);
    }

    @Nested
    @DisplayName("V60 — bảng ghi nóng")
    class HotTables {

        @Test
        @DisplayName("Bảng hàng đợi outbox_events dọn theo số dòng tuyệt đối → scale_factor = 0, threshold = 500")
        void outboxEvents_vacuumsOnAbsoluteCount() {
            // Số dòng SỐNG của bảng hàng đợi luôn gần 0 (job GC dọn mỗi đêm), nên ngưỡng
            // theo tỉ lệ mặc định 20% là vô nghĩa với nó.
            assertThat(reloptionsOf("outbox_events"))
                    .as("outbox_events phải tắt phần tỉ lệ và chốt ngưỡng theo số lượng")
                    .contains("autovacuum_vacuum_scale_factor=0", "autovacuum_vacuum_threshold=500");
        }

        @Test
        @DisplayName("background_tasks cũng là hàng đợi → cùng bộ ngưỡng với outbox_events")
        void backgroundTasks_vacuumsOnAbsoluteCount() {
            assertThat(reloptionsOf("background_tasks"))
                    .contains("autovacuum_vacuum_scale_factor=0", "autovacuum_vacuum_threshold=500");
        }

        @Test
        @DisplayName("Bảng nhỏ bị UPDATE dày dọn sớm gấp 4 lần mặc định → scale_factor = 0.05")
        void frequentlyUpdatedTables_vacuumFourTimesEarlier() {
            // conversations đổi mỗi tin nhắn, conversation_members đổi mỗi lần đọc,
            // device_tokens đổi mỗi lần mở app, refresh_tokens đổi mỗi phiên đăng nhập.
            List<String> frequentlyUpdatedTables =
                    List.of("conversations", "conversation_members", "device_tokens", "refresh_tokens");

            for (String tableName : frequentlyUpdatedTables) {
                assertThat(reloptionsOf(tableName))
                        .as("bảng %s bị UPDATE dày nên phải có ngưỡng riêng", tableName)
                        .contains("autovacuum_vacuum_scale_factor=0.05");
            }
        }

        @Test
        @DisplayName("Bảng phụ trợ của tin nhắn nhận ngưỡng nới hơn → scale_factor = 0.1")
        void messageChildTables_vacuumTwiceEarlier() {
            List<String> messageChildTables =
                    List.of("message_reactions", "user_message_hidden", "message_bookmarks");

            for (String tableName : messageChildTables) {
                assertThat(reloptionsOf(tableName))
                        .as("bảng %s tăng một chiều theo lượng tin nhắn", tableName)
                        .contains("autovacuum_vacuum_scale_factor=0.1");
            }
        }

        @Test
        @DisplayName("Mọi phân vùng messages đã có đều nhận ngưỡng ANALYZE sớm và ngưỡng VACUUM theo INSERT")
        void everyExistingPartition_hasMaintenanceThresholds() {
            List<String> partitionNames = jdbcTemplate.queryForList("""
                    SELECT child.relname
                      FROM pg_inherits
                      JOIN pg_class child ON child.oid = pg_inherits.inhrelid
                      JOIN pg_class parent ON parent.oid = pg_inherits.inhparent
                     WHERE parent.relname = 'messages'
                    """, String.class);

            assertThat(partitionNames).as("phải có sẵn phân vùng để kiểm tra").isNotEmpty();
            for (String partitionName : partitionNames) {
                assertThat(reloptionsOf(partitionName))
                        .as("phân vùng %s bị bỏ sót — reloptions không kế thừa từ bảng cha", partitionName)
                        .contains("autovacuum_analyze_scale_factor=0.02",
                                  "autovacuum_vacuum_insert_scale_factor=0.05");
            }
        }
    }

    @Nested
    @DisplayName("Phân vùng tháng mới do scheduler tạo")
    class NewlyCreatedPartition {

        @AfterEach
        void dropTestPartition() {
            jdbcTemplate.execute("DROP TABLE IF EXISTS " + FAR_FUTURE_PARTITION);
        }

        @Test
        @DisplayName("Phân vùng vừa tạo nhận cùng bộ ngưỡng như V60, không rơi về mặc định 0.2")
        void newPartition_inheritsNothingSoSchedulerMustSetItExplicitly() {
            // given — chưa có phân vùng nào cho tháng này
            jdbcTemplate.execute("DROP TABLE IF EXISTS " + FAR_FUTURE_PARTITION);

            // when
            partitionScheduler.createPartitionForMonth(FAR_FUTURE_MONTH);

            // then
            assertThat(reloptionsOf(FAR_FUTURE_PARTITION))
                    .as("phân vùng của tháng tới là bảng nóng nhất hệ thống trong suốt tháng đó")
                    .contains("autovacuum_analyze_scale_factor=0.02",
                              "autovacuum_analyze_threshold=1000",
                              "autovacuum_vacuum_insert_scale_factor=0.05",
                              "autovacuum_vacuum_insert_threshold=1000");
        }

        @Test
        @DisplayName("Gọi lại lần hai không lỗi và không đổi gì — job chạy hàng ngày trên cùng một tháng")
        void createPartitionTwice_isIdempotent() {
            partitionScheduler.createPartitionForMonth(FAR_FUTURE_MONTH);
            List<String> optionsAfterFirstRun = reloptionsOf(FAR_FUTURE_PARTITION);

            partitionScheduler.createPartitionForMonth(FAR_FUTURE_MONTH);

            assertThat(reloptionsOf(FAR_FUTURE_PARTITION)).isEqualTo(optionsAfterFirstRun);
        }
    }
}
