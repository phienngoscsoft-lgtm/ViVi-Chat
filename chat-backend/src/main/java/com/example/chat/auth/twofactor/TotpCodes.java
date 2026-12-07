package com.example.chat.auth.twofactor;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.time.Instant;
import java.util.OptionalLong;

/**
 * Mã TOTP theo RFC 6238 với tham số mặc định mà Google/Microsoft Authenticator dùng:
 * HMAC-SHA1, 6 chữ số, bước 30 giây.
 */
final class TotpCodes {

    static final int DIGITS = 6;
    private static final long STEP_SECONDS = 30;
    private static final String HMAC_ALGORITHM = "HmacSHA1";
    private static final int[] POWERS_OF_TEN = {1, 10, 100, 1_000, 10_000, 100_000, 1_000_000};

    /**
     * Chấp nhận lệch ±1 bước (±30 giây) cho đồng hồ điện thoại chạy sai — mức chuẩn
     * RFC 6238 khuyến nghị.
     */
    private static final int ALLOWED_DRIFT_STEPS = 1;

    private TotpCodes() {}

    static long stepAt(Instant time) {
        return time.getEpochSecond() / STEP_SECONDS;
    }

    static String codeAt(byte[] secret, long step) {
        try {
            var mac = Mac.getInstance(HMAC_ALGORITHM);
            mac.init(new SecretKeySpec(secret, HMAC_ALGORITHM));
            byte[] hash = mac.doFinal(ByteBuffer.allocate(Long.BYTES).putLong(step).array());
            // Dynamic truncation (RFC 4226 §5.3).
            int offset = hash[hash.length - 1] & 0x0F;
            int binary = ((hash[offset] & 0x7F) << 24)
                    | ((hash[offset + 1] & 0xFF) << 16)
                    | ((hash[offset + 2] & 0xFF) << 8)
                    | (hash[offset + 3] & 0xFF);
            int otp = binary % POWERS_OF_TEN[DIGITS];
            return String.format("%0" + DIGITS + "d", otp);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("JVM không hỗ trợ " + HMAC_ALGORITHM, e);
        }
    }

    /**
     * @return bước thời gian khớp mã, hoặc rỗng nếu sai. Bước trả về để nơi gọi chặn
     *         dùng lại cùng một mã.
     */
    static OptionalLong matchingStep(byte[] secret, String code, Instant now) {
        if (code == null || code.length() != DIGITS) {
            return OptionalLong.empty();
        }
        long current = stepAt(now);
        for (long step = current - ALLOWED_DRIFT_STEPS; step <= current + ALLOWED_DRIFT_STEPS; step++) {
            // So sánh thời gian hằng để không lộ mã qua thời gian phản hồi.
            if (MessageDigest.isEqual(codeAt(secret, step).getBytes(), code.getBytes())) {
                return OptionalLong.of(step);
            }
        }
        return OptionalLong.empty();
    }
}
