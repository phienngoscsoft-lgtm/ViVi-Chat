package com.example.chat.auth;

import com.example.chat.config.AppProperties;
import io.jsonwebtoken.Claims;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

import java.lang.reflect.Field;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class AppJwtServiceTest {

    private AppJwtService service;

    @BeforeEach
    void setUp() {
        var props = new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 60, 30, 5),
                new AppProperties.Cors(List.of("http://localhost:5000")),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                null,
                new AppProperties.ReadReceipts(50)
        );
        service = new AppJwtService(props);
    }

    @Test
    void issue_then_parse_round_trip_carries_userId_and_username() {
        String userId = "u_abc123def456";
        String username = "alice";

        String token = service.issue(userId, username);
        Claims claims = service.parse(token);

        assertThat(claims.getSubject()).isEqualTo(userId);
        assertThat(claims.get("u")).isEqualTo(username);
        assertThat(claims.getIssuedAt()).isNotNull();
        assertThat(claims.getExpiration()).isAfter(claims.getIssuedAt());
    }

    @Test
    void parse_rejects_tampered_signature() {
        String token = service.issue("u_xxxxxxxxxxxx", "bob");
        String tampered = token.substring(0, token.length() - 4) + "AAAA";

        assertThatThrownBy(() -> service.parse(tampered))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void parse_rejects_random_garbage() {
        assertThatThrownBy(() -> service.parse("this.is.junk"))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void parse_rejects_expired_token() throws Exception {
        var expiredProps = new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", -1, 30, 5),
                new AppProperties.Cors(List.of()),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                null,
                new AppProperties.ReadReceipts(50)
        );
        var expiredService = new AppJwtService(expiredProps);
        String token = expiredService.issue("u_xxx", "alice");

        Thread.sleep(50);

        assertThatThrownBy(() -> service.parse(token))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void ttl_seconds_matches_configured_minutes() throws Exception {
        Field f = AppJwtService.class.getDeclaredField("ttlMinutes");
        f.setAccessible(true);
        int minutes = (int) f.get(service);
        assertThat(service.ttlSeconds()).isEqualTo(minutes * 60);
    }

    @Test
    void refresh_token_ttl_seconds_matches_configured_days() throws Exception {
        Field f = AppJwtService.class.getDeclaredField("refreshTokenTtlDays");
        f.setAccessible(true);
        int days = (int) f.get(service);
        assertThat(service.refreshTokenTtlSeconds()).isEqualTo(days * 24 * 60 * 60);
    }
}
