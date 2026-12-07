package com.example.chat.auth;

import com.example.chat.config.AppProperties;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Date;

@Service
public class AppJwtService {

    private final SecretKey key;
    private final int ttlMinutes;
    private final int refreshTokenTtlDays;
    private final int maxDevices;

    public AppJwtService(AppProperties props) {
        this.key = Keys.hmacShaKeyFor(props.jwt().secret().getBytes());
        this.ttlMinutes = props.jwt().ttlMinutes();
        this.refreshTokenTtlDays = props.jwt().refreshTokenTtlDays();
        this.maxDevices = props.jwt().maxDevices();
    }

    public int maxDevices() {
        return maxDevices;
    }

    /** Claim đánh dấu "mật khẩu do admin đặt hộ, phải đổi trước khi dùng app". */
    public static final String MUST_CHANGE_PASSWORD_CLAIM = "mcp";

    /**
     * Mã phiên đăng nhập ({@code refresh_tokens.session_id}). Filter tra mã này ở mỗi
     * request để một phiên bị đá (vượt giới hạn thiết bị) chết ngay, không đợi token
     * hết hạn.
     */
    public static final String SESSION_ID_CLAIM = "sid";

    /** Feature 043 — chính sách bắt buộc 2FA mà người này chưa bật; chỉ được làm việc thiết lập. */
    public static final String TWO_FACTOR_SETUP_REQUIRED_CLAIM = "tfs";

    /** Token không gắn phiên nào — chỉ dành cho test; đường đăng nhập thật luôn có mã phiên. */
    public String issue(String userId, String username) {
        return issue(userId, username, false);
    }

    /** Token không gắn phiên nào — chỉ dành cho test; đường đăng nhập thật luôn có mã phiên. */
    public String issue(String userId, String username, boolean mustChangePassword) {
        return issue(userId, username, mustChangePassword, null);
    }

    /**
     * Cờ buộc đổi mật khẩu đi kèm token thay vì tra DB mỗi request: token sống tối đa
     * {@code ttlMinutes} và mọi đường đổi mật khẩu đều phát lại token, nên độ trễ
     * đồng bộ là không có.
     *
     * @param sessionId {@code null} = token không gắn phiên, filter không kiểm phiên.
     */
    public String issue(String userId, String username, boolean mustChangePassword, String sessionId) {
        return issue(userId, username, mustChangePassword, false, sessionId);
    }

    /** @param twoFactorSetupRequired xem {@link #TWO_FACTOR_SETUP_REQUIRED_CLAIM} */
    public String issue(String userId, String username, boolean mustChangePassword,
                        boolean twoFactorSetupRequired, String sessionId) {
        Instant now = Instant.now();
        var builder = Jwts.builder()
                .subject(userId)
                .claim("u", username)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(ttlMinutes, ChronoUnit.MINUTES)));
        if (mustChangePassword) {
            builder.claim(MUST_CHANGE_PASSWORD_CLAIM, true);
        }
        if (sessionId != null) {
            builder.claim(SESSION_ID_CLAIM, sessionId);
        }
        if (twoFactorSetupRequired) {
            builder.claim(TWO_FACTOR_SETUP_REQUIRED_CLAIM, true);
        }
        return builder.signWith(key).compact();
    }

    public int ttlSeconds() {
        return ttlMinutes * 60;
    }

    public int refreshTokenTtlSeconds() {
        return refreshTokenTtlDays * 24 * 60 * 60;
    }

    public Claims parse(String token) {
        try {
            return Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload();
        } catch (JwtException e) {
            throw new IllegalArgumentException("Invalid token", e);
        }
    }
}
