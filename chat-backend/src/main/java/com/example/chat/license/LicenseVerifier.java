package com.example.chat.license;

import com.fasterxml.jackson.databind.DeserializationFeature;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import org.springframework.core.io.ClassPathResource;
import org.springframework.stereotype.Component;

import java.io.File;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.security.KeyFactory;
import java.security.PublicKey;
import java.security.Signature;
import java.security.spec.X509EncodedKeySpec;
import java.util.Base64;

/**
 * Xác thực chữ ký số trên file license và đọc nội dung bên trong.
 *
 * <p>Định dạng file: {@code <payload JSON base64>.<chữ ký RSA base64>}.
 */
@Component
public class LicenseVerifier {

    private static final String PUBLIC_KEY_RESOURCE = "license_public.key";
    private static final String KEY_ALGORITHM = "RSA";
    private static final String SIGNATURE_ALGORITHM = "SHA256withRSA";
    private static final int LICENSE_PART_COUNT = 2;

    private final ObjectMapper objectMapper;
    private final PublicKey publicKey;

    public LicenseVerifier() {
        this(loadEmbeddedPublicKey());
    }

    /** Chỉ dùng cho test: cho phép xác thực bằng cặp khoá sinh trong bộ test. */
    LicenseVerifier(PublicKey publicKey) {
        this.publicKey = publicKey;
        this.objectMapper = new ObjectMapper()
                .registerModule(new JavaTimeModule())
                // Bỏ qua trường lạ trong payload: bản cài cũ vẫn đọc được license
                // phát hành sau khi thêm trường mới, thay vì dừng hệ thống của khách.
                .disable(DeserializationFeature.FAIL_ON_UNKNOWN_PROPERTIES);
    }

    /**
     * Khoá công khai CHỈ được đọc từ classpath, tức nằm trong JAR đã đóng gói.
     *
     * <p>Bản trước còn ưu tiên đọc file {@code license_public.key} cạnh thư mục
     * chạy nếu có — nghĩa là khách hàng chỉ cần thả khoá công khai của chính họ
     * vào đó rồi tự ký license vĩnh viễn, vô hiệu hoá toàn bộ cơ chế bản quyền.
     * KHÔNG mở lại nhánh đọc file ngoài này.
     *
     * <p>Nạp lỗi là lỗi đóng gói, không phải lỗi vận hành → ném ngay khi tạo bean
     * để phát hiện lúc build thay vì lúc khách chạy.
     */
    private static PublicKey loadEmbeddedPublicKey() {
        try (InputStream input = new ClassPathResource(PUBLIC_KEY_RESOURCE).getInputStream()) {
            String pem = new String(input.readAllBytes(), StandardCharsets.UTF_8)
                    .replace("-----BEGIN PUBLIC KEY-----", "")
                    .replace("-----END PUBLIC KEY-----", "")
                    .replaceAll("\\s+", "");
            byte[] derEncodedKey = Base64.getDecoder().decode(pem);
            return KeyFactory.getInstance(KEY_ALGORITHM)
                    .generatePublic(new X509EncodedKeySpec(derEncodedKey));
        } catch (Exception e) {
            throw new IllegalStateException(
                    "Không nạp được khoá công khai xác thực license từ classpath: " + PUBLIC_KEY_RESOURCE, e);
        }
    }

    /**
     * @throws IllegalArgumentException file không tồn tại hoặc sai định dạng
     * @throws SecurityException        chữ ký không khớp — file đã bị can thiệp
     */
    public LicenseData verifyAndParse(File licenseFile) throws Exception {
        if (!licenseFile.exists()) {
            throw new IllegalArgumentException(
                    "File license không tồn tại tại: " + licenseFile.getAbsolutePath());
        }

        String[] parts = Files.readString(licenseFile.toPath(), StandardCharsets.UTF_8).trim().split("\\.");
        if (parts.length != LICENSE_PART_COUNT) {
            throw new IllegalArgumentException("Định dạng file license không hợp lệ.");
        }

        byte[] payload = Base64.getDecoder().decode(parts[0]);
        byte[] signature = Base64.getDecoder().decode(parts[1]);

        if (!isSignatureValid(payload, signature)) {
            throw new SecurityException("Chữ ký trên file license không hợp lệ — file đã bị can thiệp.");
        }

        return objectMapper.readValue(payload, LicenseData.class);
    }

    private boolean isSignatureValid(byte[] payload, byte[] signature) throws Exception {
        Signature verifier = Signature.getInstance(SIGNATURE_ALGORITHM);
        verifier.initVerify(publicKey);
        verifier.update(payload);
        return verifier.verify(signature);
    }
}
