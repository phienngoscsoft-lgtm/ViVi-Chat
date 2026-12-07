package com.example.chat.license;

import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.PrivateKey;
import java.security.Signature;
import java.util.Base64;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Bộ test tự sinh cặp khoá RSA riêng — KHÔNG phụ thuộc khoá ký thật hay file
 * license.key của khách hàng, vì cả hai đều không được có mặt trong repo.
 */
@DisplayName("LicenseVerifier — xác thực chữ ký file license")
class LicenseVerifierTest {

    private static final String VALID_PAYLOAD_JSON = """
            {"customerName":"CongTyABC","hardwareId":"*",\
            "issuedAt":"2026-08-01T00:00:00Z","expiresAt":"2026-08-31T00:00:00Z","maxUsers":100}""";

    private static KeyPair signingKeyPair;
    private static KeyPair foreignKeyPair;

    @TempDir
    Path tempDir;

    private LicenseVerifier verifier;

    @BeforeAll
    static void generateKeyPairs() throws Exception {
        KeyPairGenerator generator = KeyPairGenerator.getInstance("RSA");
        generator.initialize(2048);
        signingKeyPair = generator.generateKeyPair();
        foreignKeyPair = generator.generateKeyPair();
    }

    @BeforeEach
    void setUp() {
        verifier = new LicenseVerifier(signingKeyPair.getPublic());
    }

    @Nested
    @DisplayName("License hợp lệ")
    class ValidLicense {

        @Test
        @DisplayName("Chữ ký khớp khoá công khai → đọc được đầy đủ thông tin license")
        void shouldParseAllFields_whenSignatureMatches() throws Exception {
            // given
            File licenseFile = writeSignedLicense(VALID_PAYLOAD_JSON, signingKeyPair.getPrivate());

            // when
            LicenseData license = verifier.verifyAndParse(licenseFile);

            // then
            assertThat(license.getCustomerName()).isEqualTo("CongTyABC");
            assertThat(license.getHardwareId()).isEqualTo("*");
            assertThat(license.getMaxUsers()).isEqualTo(100);
            assertThat(license.getExpiresAt()).isNotNull();
        }

        @Test
        @DisplayName("Khoảng trắng/xuống dòng thừa trong file → vẫn xác thực được")
        void shouldParse_whenFileHasSurroundingWhitespace() throws Exception {
            File licenseFile = writeSignedLicense(VALID_PAYLOAD_JSON, signingKeyPair.getPrivate());
            Files.writeString(licenseFile.toPath(), "\n  " + Files.readString(licenseFile.toPath()) + "  \n");

            assertThat(verifier.verifyAndParse(licenseFile).getCustomerName()).isEqualTo("CongTyABC");
        }
    }

    @Nested
    @DisplayName("License bị can thiệp")
    class TamperedLicense {

        @Test
        @DisplayName("Sửa payload nhưng giữ nguyên chữ ký cũ → SecurityException")
        void shouldThrowSecurityException_whenPayloadModified() throws Exception {
            // given — đổi tên khách hàng và hạn dùng, chữ ký giữ nguyên
            File licenseFile = writeSignedLicense(VALID_PAYLOAD_JSON, signingKeyPair.getPrivate());
            String originalSignature = Files.readString(licenseFile.toPath()).split("\\.")[1];
            String forgedPayload = Base64.getEncoder().encodeToString(
                    """
                    {"customerName":"Hacker","hardwareId":"*",\
                    "issuedAt":"2026-08-01T00:00:00Z","expiresAt":"2099-01-01T00:00:00Z","maxUsers":999999}"""
                            .getBytes(StandardCharsets.UTF_8));
            Files.writeString(licenseFile.toPath(), forgedPayload + "." + originalSignature);

            // when / then
            assertThatThrownBy(() -> verifier.verifyAndParse(licenseFile))
                    .isInstanceOf(SecurityException.class);
        }

        @Test
        @DisplayName("Ký bằng khoá riêng khác → SecurityException")
        void shouldThrowSecurityException_whenSignedByForeignKey() throws Exception {
            File licenseFile = writeSignedLicense(VALID_PAYLOAD_JSON, foreignKeyPair.getPrivate());

            assertThatThrownBy(() -> verifier.verifyAndParse(licenseFile))
                    .isInstanceOf(SecurityException.class);
        }
    }

    @Nested
    @DisplayName("File license hỏng hoặc thiếu")
    class BrokenLicenseFile {

        @Test
        @DisplayName("File không tồn tại → IllegalArgumentException")
        void shouldThrowIllegalArgument_whenFileMissing() {
            File missingFile = tempDir.resolve("khong-ton-tai.key").toFile();

            assertThatThrownBy(() -> verifier.verifyAndParse(missingFile))
                    .isInstanceOf(IllegalArgumentException.class);
        }

        @Test
        @DisplayName("Nội dung không đúng dạng payload.signature → IllegalArgumentException")
        void shouldThrowIllegalArgument_whenFormatInvalid() throws Exception {
            File licenseFile = tempDir.resolve("sai-dinh-dang.key").toFile();
            Files.writeString(licenseFile.toPath(), "khong-phai-license");

            assertThatThrownBy(() -> verifier.verifyAndParse(licenseFile))
                    .isInstanceOf(IllegalArgumentException.class);
        }
    }

    @Nested
    @DisplayName("Khoá công khai đóng gói trong JAR")
    class EmbeddedPublicKey {

        @Test
        @DisplayName("Nạp được license_public.key từ classpath → khởi tạo bean không lỗi")
        void shouldLoadEmbeddedKey_whenResourcePackaged() {
            // Bảo vệ trường hợp quên đóng gói license_public.key: bản giao khách sẽ
            // không xác thực được license nào và crash-loop ngay khi khởi động.
            assertThatCode(LicenseVerifier::new).doesNotThrowAnyException();
        }
    }

    private File writeSignedLicense(String payloadJson, PrivateKey privateKey) throws Exception {
        byte[] payload = payloadJson.getBytes(StandardCharsets.UTF_8);

        Signature signer = Signature.getInstance("SHA256withRSA");
        signer.initSign(privateKey);
        signer.update(payload);
        byte[] signature = signer.sign();

        File licenseFile = tempDir.resolve("license.key").toFile();
        Files.writeString(licenseFile.toPath(),
                Base64.getEncoder().encodeToString(payload) + "." + Base64.getEncoder().encodeToString(signature));
        return licenseFile;
    }
}
