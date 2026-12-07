package com.example.chat.auth.twofactor;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.common.ApiException;
import com.example.chat.user.User;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;
import java.util.OptionalLong;
import java.util.regex.Pattern;

/**
 * Xác thực 2 lớp bằng mã TOTP (feature 043): thiết lập, xác nhận, tắt, và kiểm mã
 * khi đăng nhập — bằng mã 6 số từ app Authenticator hoặc một mã dự phòng.
 */
@Service
public class TwoFactorService {

    public static final String INVALID_CODE = "INVALID_TWO_FACTOR_CODE";
    public static final String NOT_ENABLED = "TWO_FACTOR_NOT_ENABLED";
    public static final String SETUP_NOT_STARTED = "TWO_FACTOR_SETUP_NOT_STARTED";

    static final int RECOVERY_CODE_COUNT = 10;
    private static final int SECRET_BYTES = 20; // 160 bit — độ dài RFC 4226 khuyến nghị cho HMAC-SHA1
    private static final int RECOVERY_CODE_HALF_LENGTH = 5;
    /** Bỏ 0/O, 1/I/L để đọc qua điện thoại không nhầm. */
    private static final String RECOVERY_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
    private static final Pattern TOTP_CODE = Pattern.compile("\\d{" + TotpCodes.DIGITS + "}");

    private final TwoFactorRepository repository;
    private final TwoFactorSecretCipher cipher;
    private final TwoFactorProperties props;
    private final AuditRecorder auditRecorder;
    private final SecureRandom random = new SecureRandom();

    public TwoFactorService(TwoFactorRepository repository,
                            TwoFactorSecretCipher cipher,
                            TwoFactorProperties props,
                            AuditRecorder auditRecorder) {
        this.repository = repository;
        this.cipher = cipher;
        this.props = props;
        this.auditRecorder = auditRecorder;
    }

    @Transactional(readOnly = true)
    public TwoFactorDtos.Status status(User user) {
        boolean enabled = repository.isEnabled(user.id());
        int remaining = enabled ? repository.unusedRecoveryCodes(user.id()).size() : 0;
        return new TwoFactorDtos.Status(enabled, remaining, isEnrollmentRequired(user, enabled));
    }

    @Transactional(readOnly = true)
    public boolean isEnabled(String userId) {
        return repository.isEnabled(userId);
    }

    /** Chính sách bắt buộc 2FA áp lên người này mà họ chưa bật. */
    @Transactional(readOnly = true)
    public boolean isEnrollmentRequired(User user) {
        return isEnrollmentRequired(user, repository.isEnabled(user.id()));
    }

    /** Sinh secret mới chờ xác nhận. Gọi lại thì thay secret chờ cũ; secret đang dùng không đổi. */
    @Transactional
    public TwoFactorDtos.SetupResponse beginSetup(User user) {
        byte[] secret = new byte[SECRET_BYTES];
        random.nextBytes(secret);
        var settings = repository.find(user.id()).orElseGet(() -> new UserTwoFactorEntity(user.id()));
        settings.startSetup(cipher.encrypt(secret));
        repository.save(settings);
        String base32Secret = Base32.encode(secret);
        return new TwoFactorDtos.SetupResponse(base32Secret, otpauthUri(user.username(), base32Secret));
    }

    /** Mã đúng với secret chờ → bật 2FA, trả mã dự phòng (lần DUY NHẤT thấy bản rõ). */
    @Transactional
    public List<String> confirmSetup(User user, String code) {
        var settings = repository.findForUpdate(user.id())
                .filter(s -> s.getPendingSecretEncrypted() != null)
                .orElseThrow(() -> ApiException.badRequest(SETUP_NOT_STARTED,
                        "Chưa bắt đầu thiết lập xác thực 2 lớp."));
        OptionalLong step = TotpCodes.matchingStep(
                cipher.decrypt(settings.getPendingSecretEncrypted()), normalize(code), Instant.now());
        if (step.isEmpty()) {
            throw invalidCode();
        }
        settings.activatePendingSecret(Instant.now(), step.getAsLong());
        repository.save(settings);
        List<String> recoveryCodes = generateRecoveryCodes();
        repository.replaceRecoveryCodes(user.id(), recoveryCodes.stream().map(TwoFactorService::hash).toList());
        auditRecorder.record(AuditEntry.selfAction(AuditAction.TWO_FACTOR_ENABLED, user));
        return recoveryCodes;
    }

    /** Tắt 2FA — phải chứng minh còn giữ app Authenticator hoặc một mã dự phòng. */
    @Transactional
    public void disable(User user, String code) {
        if (!repository.isEnabled(user.id())) {
            throw ApiException.badRequest(NOT_ENABLED, "Tài khoản chưa bật xác thực 2 lớp.");
        }
        if (!verifyCode(user, code)) {
            throw invalidCode();
        }
        repository.deleteAllOf(user.id());
        auditRecorder.record(AuditEntry.selfAction(AuditAction.TWO_FACTOR_DISABLED, user));
    }

    /** Admin gỡ 2FA cho người mất điện thoại; lần đăng nhập tới họ chỉ cần mật khẩu. */
    @Transactional
    public void resetByAdmin(String adminUserId, User target) {
        repository.deleteAllOf(target.id());
        auditRecorder.record(AuditEntry.adminAction(AuditAction.TWO_FACTOR_RESET, adminUserId, target, null));
    }

    /** Feature 045 — xoá mọi dữ liệu 2FA khi xoá dữ liệu cá nhân (đã có nhật ký riêng của thao tác xoá). */
    @Transactional
    public void forgetUser(String userId) {
        repository.deleteAllOf(userId);
    }

    /** Kiểm mã ở bước 2 đăng nhập. Mã TOTP không dùng lại được; mã dự phòng chỉ dùng một lần. */
    @Transactional
    public boolean verifyLoginCode(User user, String code) {
        return verifyCode(user, code);
    }

    private boolean verifyCode(User user, String rawCode) {
        String code = normalize(rawCode);
        if (code.isEmpty()) {
            return false;
        }
        return TOTP_CODE.matcher(code).matches()
                ? verifyTotp(user.id(), code)
                : consumeRecoveryCode(user, code);
    }

    private boolean verifyTotp(String userId, String code) {
        var settings = repository.findForUpdate(userId).filter(UserTwoFactorEntity::isEnabled).orElse(null);
        if (settings == null) {
            return false;
        }
        OptionalLong step = TotpCodes.matchingStep(
                cipher.decrypt(settings.getSecretEncrypted()), code, Instant.now());
        Long lastUsed = settings.getLastUsedStep();
        if (step.isEmpty() || (lastUsed != null && step.getAsLong() <= lastUsed)) {
            return false; // sai, hoặc mã đã dùng — chặn kẻ nhìn trộm dùng lại trong 30 giây
        }
        settings.markStepUsed(step.getAsLong());
        repository.save(settings);
        return true;
    }

    private boolean consumeRecoveryCode(User user, String code) {
        byte[] candidate = hash(code).getBytes(StandardCharsets.US_ASCII);
        for (RecoveryCodeEntity stored : repository.unusedRecoveryCodes(user.id())) {
            if (MessageDigest.isEqual(stored.getCodeHash().getBytes(StandardCharsets.US_ASCII), candidate)) {
                stored.markUsed(Instant.now());
                repository.saveRecoveryCode(stored);
                auditRecorder.record(AuditEntry.selfAction(AuditAction.TWO_FACTOR_RECOVERY_CODE_USED, user));
                return true;
            }
        }
        return false;
    }

    private boolean isEnrollmentRequired(User user, boolean enabled) {
        return !enabled && props.requiresEnrollment(user.isAdmin());
    }

    private List<String> generateRecoveryCodes() {
        var codes = new ArrayList<String>(RECOVERY_CODE_COUNT);
        for (int i = 0; i < RECOVERY_CODE_COUNT; i++) {
            codes.add(randomChars(RECOVERY_CODE_HALF_LENGTH) + "-" + randomChars(RECOVERY_CODE_HALF_LENGTH));
        }
        return codes;
    }

    private String randomChars(int length) {
        var out = new StringBuilder(length);
        for (int i = 0; i < length; i++) {
            out.append(RECOVERY_ALPHABET.charAt(random.nextInt(RECOVERY_ALPHABET.length())));
        }
        return out.toString();
    }

    private String otpauthUri(String username, String base32Secret) {
        String issuer = urlEncode(props.issuer());
        return "otpauth://totp/" + issuer + ":" + urlEncode(username)
                + "?secret=" + base32Secret
                + "&issuer=" + issuer
                + "&algorithm=SHA1&digits=" + TotpCodes.DIGITS + "&period=30";
    }

    /** Người dùng hay gõ kèm khoảng trắng / gạch ngang / chữ thường — bỏ hết trước khi so. */
    private static String normalize(String code) {
        return code == null ? "" : code.replaceAll("[\\s-]", "").toUpperCase();
    }

    private static String hash(String code) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(normalize(code).getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    private static String urlEncode(String value) {
        return URLEncoder.encode(value, StandardCharsets.UTF_8).replace("+", "%20");
    }

    private static ApiException invalidCode() {
        return ApiException.badRequest(INVALID_CODE, "Mã xác thực không đúng hoặc đã hết hạn.");
    }
}
