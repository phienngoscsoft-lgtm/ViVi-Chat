package com.example.chat.auth.twofactor;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.time.Instant;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("Mã TOTP và Base32 (TotpCodes, Base32)")
class TotpCodesTest {

    /** Secret mẫu của RFC 6238 Phụ lục B (SHA1). */
    private static final byte[] RFC_SECRET = "12345678901234567890".getBytes(StandardCharsets.US_ASCII);

    @Test
    @DisplayName("Khớp vector chuẩn RFC 6238: T=59s → 287082, T=1111111109s → 081804")
    void codeAt_matchesRfc6238Vectors() {
        // RFC cho mã 8 số 94287082 / 07081804; app Authenticator dùng 6 số cuối.
        assertThat(TotpCodes.codeAt(RFC_SECRET, TotpCodes.stepAt(Instant.ofEpochSecond(59)))).isEqualTo("287082");
        assertThat(TotpCodes.codeAt(RFC_SECRET, TotpCodes.stepAt(Instant.ofEpochSecond(1111111109))))
                .isEqualTo("081804");
    }

    @Test
    @DisplayName("Chấp nhận mã lệch ±30 giây, từ chối mã lệch 60 giây")
    void matchingStep_acceptsOneStepDriftOnly() {
        Instant now = Instant.ofEpochSecond(1_700_000_000L);
        long step = TotpCodes.stepAt(now);

        assertThat(TotpCodes.matchingStep(RFC_SECRET, TotpCodes.codeAt(RFC_SECRET, step - 1), now)).hasValue(step - 1);
        assertThat(TotpCodes.matchingStep(RFC_SECRET, TotpCodes.codeAt(RFC_SECRET, step + 1), now)).hasValue(step + 1);
        assertThat(TotpCodes.matchingStep(RFC_SECRET, TotpCodes.codeAt(RFC_SECRET, step - 2), now)).isEmpty();
    }

    @Test
    @DisplayName("Mã sai định dạng (rỗng, 5 số, chữ) → không khớp")
    void matchingStep_malformedCode_empty() {
        Instant now = Instant.now();
        assertThat(TotpCodes.matchingStep(RFC_SECRET, null, now)).isEmpty();
        assertThat(TotpCodes.matchingStep(RFC_SECRET, "12345", now)).isEmpty();
        assertThat(TotpCodes.matchingStep(RFC_SECRET, "abcdef", now)).isEmpty();
    }

    @Test
    @DisplayName("Base32: mã hoá rồi giải mã giữ nguyên dữ liệu; khớp vector RFC 4648")
    void base32_roundTripAndRfcVector() {
        assertThat(Base32.encode("foobar".getBytes(StandardCharsets.US_ASCII))).isEqualTo("MZXW6YTBOI");
        assertThat(Base32.decode("mzxw 6ytb oi")).isEqualTo("foobar".getBytes(StandardCharsets.US_ASCII));
        assertThat(Base32.decode(Base32.encode(RFC_SECRET))).isEqualTo(RFC_SECRET);
    }
}
