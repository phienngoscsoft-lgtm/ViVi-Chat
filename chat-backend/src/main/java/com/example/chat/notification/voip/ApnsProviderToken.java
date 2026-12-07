package com.example.chat.notification.voip;

import io.jsonwebtoken.Jwts;

import java.security.KeyFactory;
import java.security.PrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;

/**
 * Token xác thực backend với APNs: JWT ký ES256 bằng APNs Auth Key ({@code .p8}).
 *
 * <p>APNs bắt dùng lại token: đổi dưới 20 phút một lần thì bị từ chối
 * ({@code TooManyProviderTokenUpdates}), còn token quá 60 phút thì hết hạn. Vì vậy
 * token được giữ lại và chỉ ký mới khi đã gần hết hạn.
 */
final class ApnsProviderToken {

    /** Trong khoảng (20, 60) phút mà APNs cho phép, lệch về phía an toàn với đồng hồ lệch. */
    private static final Duration REFRESH_AFTER = Duration.ofMinutes(50);

    private static final String PEM_HEADER = "-----BEGIN PRIVATE KEY-----";
    private static final String PEM_FOOTER = "-----END PRIVATE KEY-----";

    private final PrivateKey signingKey;
    private final String keyId;
    private final String teamId;
    private final Clock clock;

    private String cachedToken;
    private Instant issuedAt;

    ApnsProviderToken(ApnsProperties properties, Clock clock) {
        this.signingKey = parseSigningKey(properties.keyBase64());
        this.keyId = properties.keyId();
        this.teamId = properties.teamId();
        this.clock = clock;
    }

    synchronized String current() {
        Instant now = clock.instant();
        if (cachedToken == null || now.isAfter(issuedAt.plus(REFRESH_AFTER))) {
            cachedToken = Jwts.builder()
                    .header().keyId(keyId).and()
                    .issuer(teamId)
                    .issuedAt(Date.from(now))
                    .signWith(signingKey, Jwts.SIG.ES256)
                    .compact();
            issuedAt = now;
        }
        return cachedToken;
    }

    /** APNs báo token hết hạn (đồng hồ hai bên lệch nhau) → lần gửi sau ký token mới. */
    synchronized void invalidate() {
        cachedToken = null;
    }

    /**
     * @param keyBase64 base64 của cả file {@code .p8} (file đó là PEM chứa khoá EC dạng PKCS#8)
     * @throws IllegalArgumentException khi giá trị không phải một khoá hợp lệ
     */
    private static PrivateKey parseSigningKey(String keyBase64) {
        try {
            String pem = new String(Base64.getDecoder().decode(keyBase64.trim()));
            String pkcs8Base64 = pem.replace(PEM_HEADER, "").replace(PEM_FOOTER, "").replaceAll("\\s", "");
            byte[] pkcs8 = Base64.getDecoder().decode(pkcs8Base64);
            return KeyFactory.getInstance("EC").generatePrivate(new PKCS8EncodedKeySpec(pkcs8));
        } catch (Exception e) {
            // Không đính kèm nguyên nhân gốc: thông điệp của nó có thể chứa một phần khoá.
            throw new IllegalArgumentException("APNs Auth Key không đọc được — cần base64 của file .p8");
        }
    }
}
