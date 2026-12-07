package com.example.chat.license;

import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Kiểm thử nhánh quyết định của {@link LicenseCheckerService} qua {@code evaluateLicense}. */
@DisplayName("LicenseCheckerService — nhánh quyết định thực thi bản quyền")
class LicenseCheckerServiceTest {

    private static final Instant NOW = Instant.parse("2026-08-04T10:00:00Z");

    @TempDir
    Path tempDir;

    private LicenseVerifier licenseVerifier;
    private LicenseAuditRepository auditRepository;
    private File licenseFile;
    private LicenseCheckerService checkerService;

    @BeforeEach
    void setUp() throws Exception {
        licenseVerifier = mock(LicenseVerifier.class);
        auditRepository = mock(LicenseAuditRepository.class);

        // Nội dung không quan trọng: LicenseVerifier đã được mock, file chỉ cần tồn tại.
        licenseFile = tempDir.resolve("license.key").toFile();
        Files.writeString(licenseFile.toPath(), "payload.signature");

        checkerService = new LicenseCheckerService(
                licenseVerifier,
                auditRepository,
                new LicenseProperties(licenseFile.getAbsolutePath()));

        when(auditRepository.findLastActiveAt()).thenReturn(Optional.empty());
    }

    @Nested
    @DisplayName("Hạn dùng thử")
    class Expiry {

        @Test
        @DisplayName("License còn hạn → hợp lệ và ghi lại mốc thời gian hoạt động")
        void shouldBeValid_whenNotYetExpired() throws Exception {
            givenLicense(licenseExpiringAt(NOW.plus(Duration.ofDays(10))));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.valid()).isTrue();
            verify(auditRepository).recordActiveAt(NOW);
        }

        @Test
        @DisplayName("Còn trên 7 ngày → trạng thái ACTIVE, chưa cảnh báo")
        void shouldBeActive_whenFarFromExpiry() throws Exception {
            givenLicense(licenseExpiringAt(NOW.plus(Duration.ofDays(10))));

            assertThat(checkerService.evaluateLicense(NOW).status()).isEqualTo(LicenseStatus.ACTIVE);
        }

        @Test
        @DisplayName("Còn dưới 7 ngày → EXPIRING_SOON, hệ thống vẫn chạy")
        void shouldWarn_whenExpiryWithinWarningWindow() throws Exception {
            givenLicense(licenseExpiringAt(NOW.plus(Duration.ofDays(3))));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.status()).isEqualTo(LicenseStatus.EXPIRING_SOON);
            assertThat(outcome.valid()).isTrue();
        }

        @Test
        @DisplayName("Quá hạn nhưng trong 7 ngày ân hạn → GRACE, hệ thống KHÔNG bị khoá")
        void shouldKeepRunning_whenWithinGracePeriod() throws Exception {
            givenLicense(licenseExpiringAt(NOW.minus(Duration.ofDays(3))));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.status()).isEqualTo(LicenseStatus.GRACE);
            assertThat(outcome.valid()).isTrue();
            verify(auditRepository).recordActiveAt(NOW);
        }

        @Test
        @DisplayName("Quá hạn và hết luôn ân hạn → không hợp lệ, báo HẾT HẠN")
        void shouldBeInvalid_whenGracePeriodExhausted() throws Exception {
            givenLicense(licenseExpiringAt(NOW.minus(Duration.ofDays(8))));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.valid()).isFalse();
            assertThat(outcome.failureReason()).contains("HẾT HẠN");
            verify(auditRepository, never()).recordActiveAt(any());
        }

        @Test
        @DisplayName("License không ghi hạn dùng (vĩnh viễn) → hợp lệ")
        void shouldBeValid_whenNoExpiryConfigured() throws Exception {
            givenLicense(licenseExpiringAt(null));

            assertThat(checkerService.evaluateLicense(NOW).valid()).isTrue();
        }
    }

    @Nested
    @DisplayName("Hạn mức người dùng")
    class UserLimit {

        @Test
        @DisplayName("Chưa kiểm tra license lần nào → chưa áp hạn mức nào")
        void shouldHaveNoLimit_beforeFirstCheck() {
            assertThat(checkerService.currentUserLimit()).isEmpty();
        }

        @Test
        @DisplayName("License hợp lệ ghi maxUsers=200 → áp hạn mức 200")
        void shouldExposeLimit_whenLicenseValid() throws Exception {
            givenLicense(new LicenseData("CongTyABC", "*", NOW, NOW.plus(Duration.ofDays(30)), 200));

            checkerService.evaluateLicense(NOW);

            assertThat(checkerService.currentUserLimit()).contains(200);
        }

        @Test
        @DisplayName("Hết cả ân hạn → không áp hạn mức (hệ thống bị khoá, không phục vụ request nào)")
        void shouldNotExposeLimit_whenLicenseRejected() throws Exception {
            givenLicense(new LicenseData("CongTyABC", "*", NOW, NOW.minus(Duration.ofDays(30)), 200));

            checkerService.evaluateLicense(NOW);

            assertThat(checkerService.currentUserLimit()).isEmpty();
        }
    }

    @Nested
    @DisplayName("Ảnh chụp trạng thái cho client")
    class Snapshot {

        @Test
        @DisplayName("Chưa kiểm tra lần nào → chưa có trạng thái để hiển thị")
        void shouldHaveNoSnapshot_beforeFirstCheck() {
            assertThat(checkerService.currentSnapshot()).isEmpty();
        }

        @Test
        @DisplayName("License còn hạn → ghi nhận tên khách hàng, ngày hết hạn và mốc hết ân hạn")
        void shouldExposeSnapshot_whenLicenseValid() throws Exception {
            Instant expiresAt = NOW.plus(Duration.ofDays(10));
            givenLicense(licenseExpiringAt(expiresAt));

            checkerService.evaluateLicense(NOW);

            assertThat(checkerService.currentSnapshot()).hasValueSatisfying(snapshot -> {
                assertThat(snapshot.status()).isEqualTo(LicenseStatus.ACTIVE);
                assertThat(snapshot.customerName()).isEqualTo("CongTyABC");
                assertThat(snapshot.expiresAt()).isEqualTo(expiresAt);
                assertThat(snapshot.graceEndsAt())
                        .as("mốc dừng hệ thống = ngày hết hạn + 7 ngày ân hạn")
                        .isEqualTo(expiresAt.plus(Duration.ofDays(7)));
            });
        }

        @Test
        @DisplayName("License không có hạn dùng → không có mốc hết ân hạn")
        void shouldHaveNoGraceDeadline_whenLicenseNeverExpires() throws Exception {
            givenLicense(licenseExpiringAt(null));

            checkerService.evaluateLicense(NOW);

            assertThat(checkerService.currentSnapshot()).hasValueSatisfying(
                    snapshot -> assertThat(snapshot.graceEndsAt()).isNull());
        }
    }

    @Nested
    @DisplayName("Khoá theo phần cứng")
    class HardwareBinding {

        @Test
        @DisplayName("Hardware ID là '*' → chạy được trên mọi máy chủ")
        void shouldBeValid_whenHardwareIdIsWildcard() throws Exception {
            givenLicense(new LicenseData("CongTyABC", "*", NOW, NOW.plus(Duration.ofDays(30)), 100));

            assertThat(checkerService.evaluateLicense(NOW).valid()).isTrue();
        }

        @Test
        @DisplayName("Hardware ID khác máy chủ hiện tại → không hợp lệ")
        void shouldBeInvalid_whenHardwareIdMismatches() throws Exception {
            givenLicense(new LicenseData(
                    "CongTyABC", "00DEADBEEF00", NOW, NOW.plus(Duration.ofDays(30)), 100));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.valid()).isFalse();
            assertThat(outcome.failureReason()).contains("Hardware ID không khớp");
        }

        @Test
        @DisplayName("Hardware ID đúng máy chủ hiện tại → hợp lệ")
        void shouldBeValid_whenHardwareIdMatchesCurrentMachine() throws Exception {
            givenLicense(new LicenseData(
                    "CongTyABC", HardwareUtil.getHardwareId(), NOW, NOW.plus(Duration.ofDays(30)), 100));

            assertThat(checkerService.evaluateLicense(NOW).valid()).isTrue();
        }
    }

    @Nested
    @DisplayName("Chống lùi giờ hệ thống")
    class ClockRollback {

        @Test
        @DisplayName("Giờ máy chủ lùi xa hơn ngưỡng lệch cho phép → không hợp lệ")
        void shouldBeInvalid_whenClockRolledBackBeyondDrift() throws Exception {
            givenLicense(licenseExpiringAt(NOW.plus(Duration.ofDays(10))));
            when(auditRepository.findLastActiveAt())
                    .thenReturn(Optional.of(NOW.plus(Duration.ofHours(5))));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.valid()).isFalse();
            assertThat(outcome.failureReason()).contains("LÙI GIỜ");
        }

        @Test
        @DisplayName("Lệch giờ nhỏ trong ngưỡng NTP → vẫn hợp lệ")
        void shouldBeValid_whenClockDriftWithinAllowance() throws Exception {
            givenLicense(licenseExpiringAt(NOW.plus(Duration.ofDays(10))));
            when(auditRepository.findLastActiveAt())
                    .thenReturn(Optional.of(NOW.plus(Duration.ofMinutes(30))));

            assertThat(checkerService.evaluateLicense(NOW).valid()).isTrue();
        }

        @Test
        @DisplayName("Chưa đọc được bảng audit (CSDL chưa migrate) → không chặn khởi động")
        void shouldBeValid_whenAuditTableUnavailable() throws Exception {
            givenLicense(licenseExpiringAt(NOW.plus(Duration.ofDays(10))));
            when(auditRepository.findLastActiveAt())
                    .thenThrow(new RuntimeException("relation system_license_audit does not exist"));

            assertThat(checkerService.evaluateLicense(NOW).valid()).isTrue();
        }
    }

    @Nested
    @DisplayName("File license thiếu hoặc không xác thực được")
    class UnusableLicenseFile {

        @Test
        @DisplayName("Không có file license → không hợp lệ, nêu đường dẫn đã tìm")
        void shouldBeInvalid_whenLicenseFileMissing() {
            LicenseCheckerService serviceWithoutLicense = new LicenseCheckerService(
                    licenseVerifier,
                    auditRepository,
                    new LicenseProperties(tempDir.resolve("khong-co.key").toString()));

            LicenseCheckOutcome outcome = serviceWithoutLicense.evaluateLicense(NOW);

            assertThat(outcome.valid()).isFalse();
            assertThat(outcome.failureReason()).contains("khong-co.key");
        }

        @Test
        @DisplayName("Chữ ký bị can thiệp → không hợp lệ")
        void shouldBeInvalid_whenSignatureRejected() throws Exception {
            when(licenseVerifier.verifyAndParse(any()))
                    .thenThrow(new SecurityException("Chữ ký trên file license không hợp lệ"));

            LicenseCheckOutcome outcome = checkerService.evaluateLicense(NOW);

            assertThat(outcome.valid()).isFalse();
            assertThat(outcome.failureReason()).contains("Không xác thực được license");
        }
    }

    private void givenLicense(LicenseData license) throws Exception {
        when(licenseVerifier.verifyAndParse(any())).thenReturn(license);
    }

    private LicenseData licenseExpiringAt(Instant expiresAt) {
        return new LicenseData("CongTyABC", "*", NOW.minus(Duration.ofDays(1)), expiresAt, 100);
    }
}
