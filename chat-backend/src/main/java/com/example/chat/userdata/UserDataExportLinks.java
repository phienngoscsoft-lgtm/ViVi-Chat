package com.example.chat.userdata;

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
 * Link tải bản xuất dữ liệu: token ngắn hạn nằm ngay trong đường dẫn, vì bộ tải tệp
 * của app (như URL presigned của MinIO) không gắn header Authorization.
 *
 * <p>Khoá ký suy riêng từ JWT secret — token này không bao giờ được dùng như access
 * token, và access token cũng không mở được link tải.
 */
@Component
class UserDataExportLinks {

    private static final String DERIVATION_LABEL = ":vivichat-user-data-export";

    private final SecretKey key;
    private final UserDataProperties props;

    UserDataExportLinks(AppProperties appProps, UserDataProperties props) {
        this.key = Keys.hmacShaKeyFor(derive(appProps.jwt().secret()));
        this.props = props;
    }

    String issue(String targetUserId) {
        Instant now = Instant.now();
        return Jwts.builder()
                .subject(targetUserId)
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(props.exportLinkTtl())))
                .signWith(key)
                .compact();
    }

    long ttlSeconds() {
        return props.exportLinkTtl().toSeconds();
    }

    /** @return id người được xuất dữ liệu nếu token hợp lệ và còn hạn */
    Optional<String> targetUserIdOf(String token) {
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
