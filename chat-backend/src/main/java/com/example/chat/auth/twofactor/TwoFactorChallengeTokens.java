package com.example.chat.auth.twofactor;

import com.example.chat.config.AppProperties;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Component;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.Date;
import java.util.Optional;

/**
 * Token ngắn hạn chứng minh "đã đúng mật khẩu, còn thiếu mã 2FA".
 *
 * <p>Ký bằng khoá RIÊNG suy từ JWT secret: nếu dùng chung khoá với access token thì
 * {@code AuthFilter} sẽ chấp nhận token này như một phiên đăng nhập đầy đủ — bỏ qua
 * được bước 2FA.
 */
@Component
public class TwoFactorChallengeTokens {

    private static final String DERIVATION_LABEL = ":vivichat-two-factor-challenge";

    private final SecretKey key;
    private final TwoFactorProperties props;

    TwoFactorChallengeTokens(AppProperties appProps, TwoFactorProperties props) {
        this.key = Keys.hmacShaKeyFor(derive(appProps.jwt().secret()));
        this.props = props;
    }

    public String issue(String userId) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(userId)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(props.challengeTtl())))
                .signWith(key)
                .compact();
    }

    public long ttlSeconds() {
        return props.challengeTtl().toSeconds();
    }

    /** @return userId nếu token hợp lệ và còn hạn */
    public Optional<String> userIdOf(String token) {
        if (token == null || token.isBlank()) {
            return Optional.empty();
        }
        try {
            return Optional.of(Jwts.parser().verifyWith(key).build().parseSignedClaims(token).getPayload().getSubject());
        } catch (JwtException | IllegalArgumentException e) {
            return Optional.empty();
        }
    }

    private static byte[] derive(String jwtSecret) {
        try {
            return MessageDigest.getInstance("SHA-256")
                    .digest((jwtSecret + DERIVATION_LABEL).getBytes(StandardCharsets.UTF_8));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }
}
