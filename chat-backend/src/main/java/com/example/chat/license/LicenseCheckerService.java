package com.example.chat.license;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

import java.io.File;
import java.security.CodeSource;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Optional;

/**
 * Thực thi bản quyền on-premise: kiểm tra lúc khởi động và mỗi giờ một lần, khoá
 * toàn bộ API khi license bị can thiệp, sai máy chủ, phát hiện lùi giờ, hoặc hết
 * cả thời gian ân hạn sau ngày hết hạn.
 */
@Service
public class LicenseCheckerService {

    private static final Logger log = LoggerFactory.getLogger(LicenseCheckerService.class);

    // Phải là hằng biên dịch để dùng được trong @Scheduled.
    private static final long RECHECK_INTERVAL_MS = 60L * 60L * 1000L;

    /** Hardware ID mang giá trị này nghĩa là license chạy được trên mọi máy chủ. */
    private static final String ANY_HARDWARE = "*";

    /**
     * Ngưỡng lệch giờ vẫn coi là hiệu chỉnh NTP bình thường. Để quá ngắn (bản đầu
     * dùng 10 phút) thì một lần đồng bộ giờ trên máy chủ lệch nhiều là đủ làm sập
     * hệ thống thật của khách.
     */
    private static final Duration ALLOWED_CLOCK_DRIFT = Duration.ofHours(1);

    /** Còn dưới ngần này là bắt đầu cảnh báo trên giao diện người dùng. */
    private static final Duration EXPIRY_WARNING_WINDOW = Duration.ofDays(7);

    /**
     * Sau ngày hết hạn, hệ thống vẫn chạy thêm ngần này trước khi dừng hẳn.
     *
     * <p>Cố ý là hằng số trong mã, KHÔNG phải property: nếu cấu hình được qua
     * {@code .env} thì khách hàng tự gia hạn vô thời hạn bằng một dòng cấu hình.
     * Muốn ân hạn khác nhau theo khách thì phải đưa vào payload đã ký của license.
     */
    private static final Duration GRACE_PERIOD = Duration.ofDays(7);

    private final LicenseVerifier licenseVerifier;
    private final LicenseAuditRepository auditRepository;
    private final LicenseProperties properties;

    /**
     * Kết quả kiểm tra thành công gần nhất; {@code null} khi chưa kiểm tra lần nào
     * hoặc không thực thi bản quyền. Đọc từ luồng xử lý request nên phải volatile.
     */
    private volatile LicenseSnapshot snapshot;

    /**
     * Lý do hệ thống đang bị khoá, hoặc {@code null} khi hoạt động bình thường.
     *
     * <p>Trước đây gặp license hỏng/hết hạn là gọi thẳng {@code System.exit}. Tiến
     * trình chết thì client chỉ nhận được "connection refused" và không có cách nào
     * biết nguyên nhân — người dùng tưởng hệ thống lỗi kỹ thuật. Nay giữ tiến trình
     * sống nhưng {@link LicenseEnforcementFilter} chặn toàn bộ API và trả về lý do,
     * nên ứng dụng hiển thị được thông báo chính xác. Hiệu lực thương mại không đổi:
     * không endpoint nào dùng được cho tới khi gia hạn.
     */
    private volatile String lockReason;

    public LicenseCheckerService(LicenseVerifier licenseVerifier,
                                 LicenseAuditRepository auditRepository,
                                 LicenseProperties properties) {
        this.licenseVerifier = licenseVerifier;
        this.auditRepository = auditRepository;
        this.properties = properties;
    }

    @EventListener(ApplicationReadyEvent.class)
    public void enforceOnStartup() {
        enforceLicense();
    }

    /** initialDelay để lượt đầu không trùng với lượt chạy theo ApplicationReadyEvent. */
    @Scheduled(fixedRate = RECHECK_INTERVAL_MS, initialDelay = RECHECK_INTERVAL_MS)
    public void enforcePeriodically() {
        enforceLicense();
    }

    public synchronized void enforceLicense() {
        if (!isEnforcementActive()) {
            log.info("[LICENSE] Bỏ qua kiểm tra bản quyền — đang chạy từ mã đã biên dịch (dev/test), "
                    + "không phải bản JAR đóng gói giao khách.");
            return;
        }

        LicenseCheckOutcome outcome = evaluateLicense(Instant.now());
        if (outcome.valid()) {
            unlock();
        } else {
            lock(outcome.failureReason());
        }
    }

    /** Package-private để test được toàn bộ nhánh quyết định mà không dừng JVM. */
    LicenseCheckOutcome evaluateLicense(Instant now) {
        File licenseFile = new File(properties.filePath());
        if (!licenseFile.exists()) {
            return LicenseCheckOutcome.rejected(
                    "Không tìm thấy file license tại: " + licenseFile.getAbsolutePath());
        }

        LicenseData license;
        try {
            license = licenseVerifier.verifyAndParse(licenseFile);
        } catch (Exception e) {
            return LicenseCheckOutcome.rejected("Không xác thực được license: " + e.getMessage());
        }

        // Sai máy chủ hoặc lùi giờ là dấu hiệu can thiệp, KHÔNG được hưởng ân hạn.
        LicenseCheckOutcome hardware = checkHardwareMatches(license);
        if (!hardware.valid()) {
            return hardware;
        }

        LicenseCheckOutcome clock = checkClockNotRolledBack(now);
        if (!clock.valid()) {
            return clock;
        }

        LicenseCheckOutcome expiry = checkExpiry(license, now);
        if (!expiry.valid()) {
            return expiry;
        }

        recordActiveTimestamp(now);
        snapshot = snapshotOf(license, expiry.status());
        logOutcome(license, expiry);
        return expiry;
    }

    private LicenseCheckOutcome checkExpiry(LicenseData license, Instant now) {
        Instant expiresAt = license.getExpiresAt();
        if (expiresAt == null) {
            return LicenseCheckOutcome.ok(LicenseStatus.ACTIVE, null);
        }

        if (now.isBefore(expiresAt)) {
            if (Duration.between(now, expiresAt).compareTo(EXPIRY_WARNING_WINDOW) > 0) {
                return LicenseCheckOutcome.ok(LicenseStatus.ACTIVE, null);
            }
            return LicenseCheckOutcome.ok(LicenseStatus.EXPIRING_SOON, String.format(
                    "License của [%s] sẽ hết hạn lúc %s.", license.getCustomerName(), expiresAt));
        }

        Instant graceEndsAt = expiresAt.plus(GRACE_PERIOD);
        if (now.isBefore(graceEndsAt)) {
            return LicenseCheckOutcome.ok(LicenseStatus.GRACE, String.format(
                    "License của [%s] đã hết hạn lúc %s. Hệ thống chạy tạm tới %s rồi dừng.",
                    license.getCustomerName(), expiresAt, graceEndsAt));
        }

        return LicenseCheckOutcome.rejected(String.format(
                "License của [%s] đã HẾT HẠN lúc %s và hết cả thời gian ân hạn lúc %s.",
                license.getCustomerName(), expiresAt, graceEndsAt));
    }

    private LicenseCheckOutcome checkHardwareMatches(LicenseData license) {
        String allowedHardwareId = license.getHardwareId();
        if (allowedHardwareId == null || ANY_HARDWARE.equals(allowedHardwareId)) {
            return LicenseCheckOutcome.ok(LicenseStatus.ACTIVE, null);
        }

        String currentHardwareId = HardwareUtil.getHardwareId();
        if (!currentHardwareId.equalsIgnoreCase(allowedHardwareId)) {
            return LicenseCheckOutcome.rejected(String.format(
                    "Hardware ID không khớp — license cấp cho %s, máy chủ hiện tại %s.",
                    allowedHardwareId, currentHardwareId));
        }
        return LicenseCheckOutcome.ok(LicenseStatus.ACTIVE, null);
    }

    private LicenseCheckOutcome checkClockNotRolledBack(Instant now) {
        Optional<Instant> lastActiveAt;
        try {
            lastActiveAt = auditRepository.findLastActiveAt();
        } catch (Exception e) {
            // Lần khởi động đầu tiên Flyway có thể chưa tạo xong bảng: không đủ căn cứ
            // kết luận lùi giờ, và chặn ở đây sẽ khiến hệ thống không bao giờ lên được.
            log.warn("[LICENSE] Chưa đọc được mốc thời gian audit: {}", e.getMessage());
            return LicenseCheckOutcome.ok(LicenseStatus.ACTIVE, null);
        }

        if (lastActiveAt.isPresent() && now.isBefore(lastActiveAt.get().minus(ALLOWED_CLOCK_DRIFT))) {
            return LicenseCheckOutcome.rejected(String.format(
                    "Phát hiện LÙI GIỜ HỆ THỐNG — giờ máy chủ (%s) sớm hơn mốc đã ghi nhận (%s).",
                    now, lastActiveAt.get()));
        }
        return LicenseCheckOutcome.ok(LicenseStatus.ACTIVE, null);
    }

    private LicenseSnapshot snapshotOf(LicenseData license, LicenseStatus status) {
        Instant expiresAt = license.getExpiresAt();
        return new LicenseSnapshot(
                status,
                license.getCustomerName(),
                expiresAt,
                expiresAt == null ? null : expiresAt.plus(GRACE_PERIOD),
                license.getMaxUsers());
    }

    private void logOutcome(LicenseData license, LicenseCheckOutcome outcome) {
        switch (outcome.status()) {
            case GRACE -> log.error("[LICENSE] {} Liên hệ nhà cung cấp để gia hạn ngay.", outcome.message());
            case EXPIRING_SOON -> log.warn("[LICENSE] {}", outcome.message());
            default -> log.info("[LICENSE] Bản quyền hợp lệ cho [{}] — hết hạn lúc {}, hạn mức {} người dùng.",
                    license.getCustomerName(), license.getExpiresAt(),
                    license.getMaxUsers() == null ? "không giới hạn" : license.getMaxUsers());
        }
    }

    private void recordActiveTimestamp(Instant now) {
        try {
            auditRepository.recordActiveAt(now);
        } catch (Exception e) {
            log.warn("[LICENSE] Không ghi được mốc thời gian audit: {}", e.getMessage());
        }
    }

    /** Trạng thái bản quyền hiện hành, hoặc rỗng khi không thực thi bản quyền. */
    public Optional<LicenseSnapshot> currentSnapshot() {
        return Optional.ofNullable(snapshot);
    }

    /**
     * Hạn mức người dùng đang áp dụng, hoặc rỗng khi không giới hạn.
     * Dùng bởi {@link LicenseSeatGuard} lúc tạo tài khoản mới.
     */
    public Optional<Integer> currentUserLimit() {
        return currentSnapshot().map(LicenseSnapshot::maxUsers);
    }

    /** Số ngày còn lại tính từ {@code now} tới {@code deadline}; 0 nếu đã qua. */
    static long daysUntil(Instant now, Instant deadline) {
        if (deadline == null) {
            return 0;
        }
        long days = ChronoUnit.DAYS.between(now, deadline);
        return Math.max(days, 0);
    }

    /**
     * Bản quyền chỉ được thực thi khi ứng dụng chạy từ JAR đã đóng gói — tức bản
     * giao cho khách. Chạy từ {@code target/classes} (mvn spring-boot:run, test suite)
     * thì bỏ qua, nếu không mỗi lần chạy test lại cần một file license còn hạn.
     *
     * <p>Cố ý KHÔNG dùng property hay biến môi trường làm điều kiện: khách hàng sở
     * hữu máy chủ và file {@code .env}, nên bất kỳ cờ {@code bypass} nào cũng là
     * công tắc tắt bản quyền đặt sẵn trong tay họ.
     */
    private static boolean isEnforcementActive() {
        CodeSource codeSource = LicenseCheckerService.class.getProtectionDomain().getCodeSource();
        if (codeSource == null || codeSource.getLocation() == null) {
            return true; // không xác định được nguồn chạy → chọn hướng siết chặt
        }
        return codeSource.getLocation().toString().contains(".jar");
    }

    /** Lý do hệ thống đang bị khoá, rỗng khi hoạt động bình thường. */
    public Optional<String> lockReason() {
        return Optional.ofNullable(lockReason);
    }

    private void lock(String reason) {
        boolean alreadyLocked = lockReason != null;
        lockReason = reason;
        snapshot = null;
        if (alreadyLocked) {
            return; // đã khoá rồi thì không lặp lại khối log mỗi giờ
        }
        log.error("==========================================================================");
        log.error("[LICENSE] {}", reason);
        log.error("[LICENSE] HỆ THỐNG BỊ KHOÁ — mọi API trả về {}.", LicenseEnforcementFilter.LICENSE_LOCKED_CODE);
        log.error("[LICENSE] Thay file license.key hợp lệ rồi khởi động lại để mở khoá.");
        log.error("==========================================================================");
    }

    /** Mở khoá khi khách đã thay license hợp lệ — không cần khởi động lại. */
    private void unlock() {
        if (lockReason == null) {
            return;
        }
        lockReason = null;
        log.info("[LICENSE] Đã nhận license hợp lệ — hệ thống mở khoá trở lại.");
    }
}
