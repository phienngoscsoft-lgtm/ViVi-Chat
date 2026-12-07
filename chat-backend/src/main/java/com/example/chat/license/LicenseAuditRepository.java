package com.example.chat.license;

import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Optional;

/**
 * Truy cập bảng {@code system_license_audit} — mốc thời gian hoạt động gần nhất
 * của máy chủ, dùng làm căn cứ phát hiện lùi giờ hệ thống. Bảng luôn chỉ có một
 * dòng (ràng buộc {@code id = 1} trong V57).
 */
@Repository
public class LicenseAuditRepository {

    private static final String SELECT_LAST_ACTIVE_AT =
            "SELECT last_active_at FROM system_license_audit WHERE id = 1";

    private static final String UPSERT_LAST_ACTIVE_AT =
            "INSERT INTO system_license_audit (id, last_active_at, license_status, updated_at) "
                    + "VALUES (1, ?, 'ACTIVE', NOW()) "
                    + "ON CONFLICT (id) DO UPDATE SET last_active_at = EXCLUDED.last_active_at, updated_at = NOW()";

    private final JdbcTemplate jdbcTemplate;

    public LicenseAuditRepository(JdbcTemplate jdbcTemplate) {
        this.jdbcTemplate = jdbcTemplate;
    }

    public Optional<Instant> findLastActiveAt() {
        List<Timestamp> rows = jdbcTemplate.queryForList(SELECT_LAST_ACTIVE_AT, Timestamp.class);
        if (rows.isEmpty() || rows.get(0) == null) {
            return Optional.empty();
        }
        return Optional.of(rows.get(0).toInstant());
    }

    public void recordActiveAt(Instant activeAt) {
        jdbcTemplate.update(UPSERT_LAST_ACTIVE_AT, Timestamp.from(activeAt));
    }
}
