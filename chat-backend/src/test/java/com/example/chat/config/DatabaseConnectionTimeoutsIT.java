package com.example.chat.config;

import com.example.chat.centrifugo.CentrifugoClient;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Trần thời gian trên kết nối DB (rà soát DB 2026-09-26). Kết nối của app phải mang
 * trần; kết nối của Flyway thì KHÔNG — một migration dựng index trên bảng lớn mà bị
 * cắt giữa chừng thì backend không khởi động được.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Trần thời gian trên kết nối DB (DatabaseConnectionTimeoutsIT)")
class DatabaseConnectionTimeoutsIT {

    @Autowired private JdbcTemplate jdbc;
    @Autowired private Flyway flyway;

    @MockBean private CentrifugoClient centrifugoClient;

    @Test
    @DisplayName("Kết nối của app → có statement_timeout 2 phút và idle_in_transaction_session_timeout 5 phút")
    void appConnection_carriesStatementAndIdleTransactionTimeouts() {
        assertThat(jdbc.queryForObject("show statement_timeout", String.class)).isEqualTo("2min");
        assertThat(jdbc.queryForObject("show idle_in_transaction_session_timeout", String.class))
                .isEqualTo("5min");
    }

    @Test
    @DisplayName("Kết nối của Flyway → không có statement_timeout, migration dài không bị cắt")
    void flywayConnection_hasNoStatementTimeout() {
        var flywayJdbc = new JdbcTemplate(flyway.getConfiguration().getDataSource());

        assertThat(flywayJdbc.queryForObject("show statement_timeout", String.class)).isEqualTo("0");
    }
}
