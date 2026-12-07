package com.example.chat.auth.twofactor;

import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Component;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Base64;

/**
 * Mã hoá secret TOTP trước khi ghi DB (AES-256-GCM). DB lộ ra ngoài (bản sao lưu,
 * dump) thì kẻ có bản dump vẫn không sinh được mã 2FA của ai.
 *
 * <p>Định dạng lưu: Base64(IV 12 byte ‖ ciphertext+tag).
 */
@Component
class TwoFactorSecretCipher {

    private static final String TRANSFORMATION = "AES/GCM/NoPadding";
    private static final int IV_LENGTH = 12;
    private static final int TAG_BITS = 128;
    private static final int KEY_LENGTH = 32;
    /** Tách miền khi suy khoá từ JWT secret, để khoá này không trùng khoá ký token. */
    private static final String DERIVATION_LABEL = ":vivichat-two-factor-at-rest";

    private final SecretKeySpec key;
    private final SecureRandom random = new SecureRandom();

    TwoFactorSecretCipher(TwoFactorProperties props, AppProperties appProps) {
        this.key = new SecretKeySpec(resolveKey(props.encryptionKey(), appProps.jwt().secret()), "AES");
    }

    String encrypt(byte[] secret) {
        try {
            byte[] iv = new byte[IV_LENGTH];
            random.nextBytes(iv);
            var cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.ENCRYPT_MODE, key, new GCMParameterSpec(TAG_BITS, iv));
            byte[] encrypted = cipher.doFinal(secret);
            return Base64.getEncoder().encodeToString(
                    ByteBuffer.allocate(IV_LENGTH + encrypted.length).put(iv).put(encrypted).array());
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("Không mã hoá được secret 2FA", e);
        }
    }

    byte[] decrypt(String stored) {
        try {
            byte[] raw = Base64.getDecoder().decode(stored);
            var cipher = Cipher.getInstance(TRANSFORMATION);
            cipher.init(Cipher.DECRYPT_MODE, key, new GCMParameterSpec(TAG_BITS, raw, 0, IV_LENGTH));
            return cipher.doFinal(raw, IV_LENGTH, raw.length - IV_LENGTH);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("Không giải mã được secret 2FA — khoá mã hoá đã đổi?", e);
        }
    }

    private static byte[] resolveKey(String configuredKey, String jwtSecret) {
        if (configuredKey != null) {
            byte[] decoded = Base64.getDecoder().decode(configuredKey);
            if (decoded.length != KEY_LENGTH) {
                throw new IllegalStateException(
                        "app.two-factor.encryption-key phải là Base64 của đúng " + KEY_LENGTH + " byte");
            }
            return decoded;
        }
        try {
            return MessageDigest.getInstance("SHA-256")
                    .digest((jwtSecret + DERIVATION_LABEL).getBytes(StandardCharsets.UTF_8));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }
}
