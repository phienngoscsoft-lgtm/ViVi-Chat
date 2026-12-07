package com.example.chat.config;

import com.example.chat.centrifugo.CentrifugoProperties;
import com.example.chat.livekit.LivekitProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Chặn khởi động ở production khi secret quan trọng chưa được cấu hình qua biến
 * môi trường — tức vẫn đang rỗng hoặc còn dùng giá trị placeholder dev đã commit
 * trong {@code application.yml} / {@code centrifugo/config.json}.
 *
 * <p>Vì sao cần: các default trong {@code application.yml} chỉ để chạy local cho
 * tiện. Nếu lỡ deploy mà quên set env, app vẫn chạy nhưng ký JWT / cấp Centrifugo
 * token bằng secret công khai → bất kỳ ai đọc repo cũng giả mạo được token
 * (xem báo cáo SEC-05). Guard này biến "cấu hình thiếu" thành "app không khởi
 * động" thay vì "app chạy nhưng mất an toàn".
 *
 * <p>Chỉ bật ở profile {@code prod} — local ({@code make backend}) và test dùng
 * profile khác nên vẫn chạy được với placeholder.
 */
@Component
@Profile("prod")
public class SecretsGuard {

    private static final Logger log = LoggerFactory.getLogger(SecretsGuard.class);

    /**
     * Các giá trị placeholder dev đã commit trong repo. Một secret production
     * trùng bất kỳ giá trị nào ở đây coi như "chưa cấu hình".
     */
    static final Set<String> COMMITTED_DEV_PLACEHOLDERS = Set.of(
            "dev-only-secret-please-change-min-32bytes",              // app.jwt.secret
            "dev-only-centrifugo-hmac-please-change-min-32bytes",     // centrifugo.hmac-secret
            "my-api-key-doi-thanh-cua-ban",                          // centrifugo.api-key
            "my-secret-key-doi-thanh-cua-ban",                       // centrifugo/config.json hmac
            "dev-only-registration-secret",                          // app.auth.registration-secret
            "admin123",                                              // app.auth.admin-password
            "admin-secret-key",                                      // centrifugo admin secret
            "dev-only-livekit-secret-please-change-min-32bytes"      // livekit.api-secret
    );

    public SecretsGuard(
            AppProperties appProperties,
            CentrifugoProperties centrifugoProperties,
            LivekitProperties livekitProperties,
            @Value("${app.auth.admin-password:}") String adminPassword,
            @Value("${app.auth.registration-secret:}") String registrationSecret) {

        // Khóa = tên biến môi trường tương ứng để thông báo lỗi chỉ đúng chỗ cần set.
        Map<String, String> secretsByEnvName = new LinkedHashMap<>();
        secretsByEnvName.put("APP_JWT_SECRET", appProperties.jwt().secret());
        secretsByEnvName.put("CENTRIFUGO_HMAC_SECRET", centrifugoProperties.hmacSecret());
        secretsByEnvName.put("CENTRIFUGO_API_KEY", centrifugoProperties.apiKey());
        // Feature 017 — token vào room LiveKit ký bằng secret này. Thiếu → server
        // LIVEKIT_KEYS rỗng, mọi token bị từ chối 401 (gọi thoại/video hỏng câm).
        secretsByEnvName.put("LIVEKIT_API_SECRET", livekitProperties.apiSecret());
        secretsByEnvName.put("APP_ADMIN_PASSWORD", adminPassword);
        secretsByEnvName.put("APP_AUTH_REGISTRATION_SECRET", registrationSecret);

        List<String> missing = findUnconfiguredSecrets(secretsByEnvName);
        if (!missing.isEmpty()) {
            throw new IllegalStateException(
                    "Từ chối khởi động ở profile 'prod': các secret sau chưa được cấu hình qua biến môi trường "
                            + "(đang rỗng hoặc còn dùng placeholder dev đã commit): " + missing
                            + ". Hãy set các biến môi trường này với giá trị bí mật thật trước khi deploy.");
        }
        log.info("SecretsGuard: {} secret production đã được cấu hình hợp lệ.", secretsByEnvName.size());
    }

    /**
     * Trả về danh sách tên biến môi trường của những secret chưa được cấu hình
     * (null / rỗng / trùng placeholder dev). Thứ tự giữ nguyên theo đầu vào để
     * thông báo lỗi ổn định, dễ đối chiếu.
     */
    static List<String> findUnconfiguredSecrets(Map<String, String> secretsByEnvName) {
        return secretsByEnvName.entrySet().stream()
                .filter(entry -> isUnconfigured(entry.getValue()))
                .map(Map.Entry::getKey)
                .toList();
    }

    private static boolean isUnconfigured(String value) {
        return value == null
                || value.isBlank()
                || COMMITTED_DEV_PLACEHOLDERS.contains(value.trim());
    }
}
