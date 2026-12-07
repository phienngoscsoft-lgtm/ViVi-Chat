package com.example.chat.chat.message;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;

/**
 * Job chạy ngầm định kỳ kiểm tra và tạo trước phân vùng cho bảng messages.
 * Tiến trình:
 * 1. Lấy tháng hiện tại (UTC).
 * 2. Tính toán và tạo trước các phân vùng cho tháng hiện tại + 3 tháng tiếp theo.
 * 3. Chạy câu lệnh DDL: CREATE TABLE IF NOT EXISTS ... PARTITION OF messages.
 */
@Component
public class MessagePartitionScheduler {

    private static final Logger log = LoggerFactory.getLogger(MessagePartitionScheduler.class);

    /**
     * Ngưỡng autovacuum cho một phân vùng tin nhắn. Phải khớp khối tương ứng trong
     * migration V60 — V60 lo các phân vùng đã có, hằng số này lo các phân vùng sinh sau.
     * Sửa một bên mà quên bên kia thì phân vùng của tháng tới lặng lẽ quay về mặc định.
     */
    static final String PARTITION_AUTOVACUUM_OPTIONS =
            "autovacuum_analyze_scale_factor = 0.02, "
            + "autovacuum_analyze_threshold = 1000, "
            + "autovacuum_vacuum_insert_scale_factor = 0.05, "
            + "autovacuum_vacuum_insert_threshold = 1000";

    private final JdbcTemplate jdbcTemplate;

    public MessagePartitionScheduler(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    /**
     * Tự động kiểm tra và tạo trước phân vùng cho tháng hiện tại và 3 tháng tiếp theo.
     * Chạy định kỳ vào 01:00 sáng hàng ngày.
     */
    @Scheduled(cron = "${app.message.partition.cron:0 0 1 * * *}")
    public void createFuturePartitions() {
        log.info("Bắt đầu tiến trình kiểm tra và tạo trước phân vùng cho bảng messages...");
        LocalDate today = LocalDate.now(ZoneOffset.UTC);
        YearMonth currentMonth = YearMonth.from(today);

        // Tạo phân vùng cho tháng hiện tại + 3 tháng tiếp theo
        for (int i = 0; i <= 3; i++) {
            YearMonth targetMonth = currentMonth.plusMonths(i);
            createPartitionForMonth(targetMonth);
        }
        alertIfDefaultPartitionHoldsMessages();
        log.info("Hoàn thành tiến trình kiểm tra và tạo phân vùng.");
    }

    /**
     * Chạy thêm một lượt ngay khi app khởi động. Chỉ trông vào cron 01:00 là không đủ:
     * máy on-premise tắt mỗi tối thì cron không bao giờ chạy, và hết dải phân vùng tạo
     * sẵn bằng migration (tới 2027-12) là tin bắt đầu rơi vào {@code messages_default}
     * (rà soát DB 2026-09-26).
     */
    @EventListener(ApplicationReadyEvent.class)
    public void createFuturePartitionsOnStartup() {
        createFuturePartitions();
    }

    /**
     * {@code messages_default} chỉ là lưới an toàn và phải luôn rỗng. Có dòng nghĩa là
     * đã có tháng không kịp tạo phân vùng — và từ lúc đó Postgres TỪ CHỐI tạo phân vùng
     * cho tháng ấy (default đang giữ dòng thuộc khoảng này), nên cả tháng tiếp tục dồn
     * vào default và job này lỗi mỗi ngày.
     *
     * <p>Không tự sửa trong app: phải tách default ra, chuyển dòng, gắn lại — khoá cả
     * bảng messages, việc của người vận hành lúc vắng người dùng. Nên chỉ báo ERROR mỗi
     * lượt chạy cho tới khi được xử lý theo runbook.
     */
    void alertIfDefaultPartitionHoldsMessages() {
        Boolean holdsMessages = jdbcTemplate.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM messages_default)", Boolean.class);
        if (!Boolean.TRUE.equals(holdsMessages)) {
            return;
        }
        var span = jdbcTemplate.queryForMap(
                "SELECT count(*) AS total, min(created_at) AS oldest, max(created_at) AS newest FROM messages_default");
        log.error("messages_default đang giữ {} tin (created_at từ {} đến {}): các tháng này thiếu phân vùng và "
                        + "Postgres sẽ từ chối tạo phân vùng cho chúng cho tới khi dời tin ra — xử lý theo "
                        + "docs-app-chat/deploy-runbook-onprem.md, mục \"Tin nhắn rơi vào messages_default\"",
                span.get("total"), span.get("oldest"), span.get("newest"));
    }

    // package-private: test gọi thẳng với một tháng xác định, thay vì phải chờ đồng hồ
    // hệ thống trôi tới tháng đó.
    void createPartitionForMonth(YearMonth targetMonth) {
        String partitionName = partitionNameOf(targetMonth);
        if (partitionExists(partitionName)) {
            return;
        }

        LocalDate startLocalDate = targetMonth.atDay(1);
        LocalDate endLocalDate = targetMonth.plusMonths(1).atDay(1);

        String startDate = startLocalDate.format(DateTimeFormatter.ISO_LOCAL_DATE) + " 00:00:00+00";
        String endDate = endLocalDate.format(DateTimeFormatter.ISO_LOCAL_DATE) + " 00:00:00+00";

        String sql = String.format(
                "CREATE TABLE IF NOT EXISTS %s PARTITION OF messages FOR VALUES FROM ('%s') TO ('%s')",
                partitionName, startDate, endDate
        );

        try {
            jdbcTemplate.execute(sql);
            prepareForProduction(partitionName);
            log.info("Kiểm tra/tạo thành công phân vùng: {} (Phạm vi: {} đến {})", partitionName, startDate, endDate);
        } catch (Exception e) {
            log.error("Lỗi khi tạo phân vùng {} cho tháng {}: {}", partitionName, targetMonth, e.getMessage(), e);
        }
    }

    private String partitionNameOf(YearMonth month) {
        return String.format("messages_y%dm%02d", month.getYear(), month.getMonthValue());
    }

    private boolean partitionExists(String partitionName) {
        Boolean exists = jdbcTemplate.queryForObject(
                "SELECT to_regclass(?) IS NOT NULL", Boolean.class, partitionName);
        return Boolean.TRUE.equals(exists);
    }

    /**
     * Đưa phân vùng vừa tạo về đúng chế độ bảo trì như các phân vùng cũ (V60).
     *
     * <p>Hai việc, đều chỉ có tác dụng nếu làm NGAY lúc tạo:
     * <ul>
     *   <li>Ngưỡng autovacuum riêng — reloptions KHÔNG kế thừa từ bảng cha phân vùng
     *       xuống phân vùng con, nên phân vùng mới sinh ra với mặc định 0.2 và là bảng
     *       nóng nhất hệ thống trong suốt tháng đó.</li>
     *   <li>ANALYZE — phân vùng mới có thống kê rỗng. Sang ngày đầu tháng, mọi truy vấn
     *       lịch sử đều chạm nó trong khi planner vẫn tưởng nó trống rỗng, cho tới khi
     *       autovacuum tự chạy lần đầu.</li>
     * </ul>
     *
     * <p>Lỗi ở đây không làm hỏng phân vùng vừa tạo (dữ liệu vẫn ghi được), nên chỉ cảnh
     * báo chứ không ném ngược lên — mất tuning thì chậm, mất phân vùng thì mất tin nhắn.
     */
    private void prepareForProduction(String partitionName) {
        try {
            jdbcTemplate.execute("ALTER TABLE " + partitionName + " SET (" + PARTITION_AUTOVACUUM_OPTIONS + ")");
            jdbcTemplate.execute("ANALYZE " + partitionName);
        } catch (Exception e) {
            log.warn("Không áp được cấu hình bảo trì cho phân vùng {}: {}", partitionName, e.getMessage());
        }
    }
}
