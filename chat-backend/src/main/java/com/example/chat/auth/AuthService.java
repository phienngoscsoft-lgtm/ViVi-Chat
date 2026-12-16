package com.example.chat.auth;

import com.example.chat.audit.AuditAction;
import com.example.chat.audit.AuditEntry;
import com.example.chat.audit.AuditRecorder;
import com.example.chat.auth.ldap.LdapErrorCodes;
import com.example.chat.auth.twofactor.TwoFactorChallengeTokens;
import com.example.chat.auth.twofactor.TwoFactorService;
import com.example.chat.auth.ldap.LdapLoginService;
import com.example.chat.auth.ldap.LdapProperties;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.common.ApiException;
import com.example.chat.license.LicenseSeatGuard;
import com.example.chat.user.SessionRevocationReason;
import com.example.chat.user.User;
import com.example.chat.user.UserDto;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UsernameTakenException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import java.util.function.Predicate;

@Service
public class AuthService {

    private static final Logger log = LoggerFactory.getLogger(AuthService.class);

    /** Mã lỗi client dùng để hiện thông báo riêng cho tài khoản bị khoá. */
    public static final String ACCOUNT_DEACTIVATED_CODE = "ACCOUNT_DEACTIVATED";

    /** Cùng một câu cho "sai mật khẩu" và "không tồn tại", ở cả luồng nội bộ lẫn LDAP — chống dò tài khoản. */
    public static final String INVALID_CREDENTIALS_MESSAGE = "Invalid credentials";

    public static final String TWO_FACTOR_CHALLENGE_EXPIRED = "TWO_FACTOR_CHALLENGE_EXPIRED";

    private static final String USERNAME_TAKEN_MESSAGE = "Username already exists";
    private static final String INVALID_REFRESH_TOKEN_MESSAGE = "Invalid or expired refresh token";

    private final UserRepository userRepo;
    private final PasswordHasher hasher;
    private final AppJwtService jwt;
    private final AvatarProperties avatarProps;
    private final RefreshTokenRepository refreshTokenRepo;
    private final LicenseSeatGuard licenseSeatGuard;
    private final SessionRevoker sessionRevoker;
    private final LdapProperties ldapProps;
    private final LdapLoginService ldapLoginService;
    private final AuditRecorder auditRecorder;
    private final TwoFactorService twoFactorService;
    private final TwoFactorChallengeTokens twoFactorChallenges;

    public AuthService(UserRepository userRepo,
                       PasswordHasher hasher,
                       AppJwtService jwt,
                       AvatarProperties avatarProps,
                       RefreshTokenRepository refreshTokenRepo,
                       LicenseSeatGuard licenseSeatGuard,
                       SessionRevoker sessionRevoker,
                       LdapProperties ldapProps,
                       LdapLoginService ldapLoginService,
                       AuditRecorder auditRecorder,
                       TwoFactorService twoFactorService,
                       TwoFactorChallengeTokens twoFactorChallenges) {
        this.userRepo = userRepo;
        this.hasher = hasher;
        this.jwt = jwt;
        this.avatarProps = avatarProps;
        this.refreshTokenRepo = refreshTokenRepo;
        this.licenseSeatGuard = licenseSeatGuard;
        this.sessionRevoker = sessionRevoker;
        this.ldapProps = ldapProps;
        this.ldapLoginService = ldapLoginService;
        this.auditRecorder = auditRecorder;
        this.twoFactorService = twoFactorService;
        this.twoFactorChallenges = twoFactorChallenges;
    }

    @Transactional
    public AuthDtos.AuthResponse register(AuthDtos.RegisterRequest req) {
        if (userRepo.existsByUsername(req.username())) {
            throw ApiException.conflict(USERNAME_TAKEN_MESSAGE);
        }
        licenseSeatGuard.ensureSeatAvailable();
        var displayName = (req.displayName() == null || req.displayName().isBlank())
                ? req.username() : req.displayName();
        User user;
        try {
            user = userRepo.save(req.username(), hasher.hash(req.password()), displayName);
        } catch (UsernameTakenException raceLost) {
            // Lượt đăng ký song song cùng tên (khác hoa thường) vừa thắng sau bước kiểm tra trên.
            throw ApiException.conflict(USERNAME_TAKEN_MESSAGE);
        }
        return tokenFor(user);
    }

    @Transactional
    public AuthDtos.LoginResponse login(AuthDtos.LoginRequest req) {
        User user;
        try {
            user = authenticate(req);
        } catch (ApiException rejected) {
            auditRecorder.record(AuditEntry.loginFailed(req.username(), rejected.getCode()));
            throw rejected;
        }
        if (twoFactorService.isEnabled(user.id())) {
            // Đúng mật khẩu mới là một nửa — chưa mở phiên, chưa ghi "đăng nhập thành công".
            return new AuthDtos.TwoFactorChallengeResponse(
                    true, twoFactorChallenges.issue(user.id()), twoFactorChallenges.ttlSeconds());
        }
        auditRecorder.record(AuditEntry.selfAction(AuditAction.LOGIN_SUCCEEDED, user));
        return tokenFor(user);
    }

    /**
     * Bước 2 đăng nhập (feature 043): mã từ app Authenticator hoặc một mã dự phòng.
     *
     * @throws ApiException 401 {@code TWO_FACTOR_CHALLENGE_EXPIRED} khi quá thời gian nhập mã,
     *         401 {@code INVALID_TWO_FACTOR_CODE} khi sai mã
     */
    @Transactional
    public AuthDtos.AuthResponse completeTwoFactorLogin(AuthDtos.TwoFactorLoginRequest req) {
        User user = twoFactorChallenges.userIdOf(req.challengeToken())
                .flatMap(userRepo::findById)
                .orElseThrow(() -> new ApiException(HttpStatus.UNAUTHORIZED, TWO_FACTOR_CHALLENGE_EXPIRED,
                        "Phiên đăng nhập đã hết hạn. Vui lòng nhập lại mật khẩu."));
        requireActiveAccount(user);
        if (!twoFactorService.verifyLoginCode(user, req.code())) {
            auditRecorder.record(AuditEntry.loginFailed(user.username(), TwoFactorService.INVALID_CODE));
            throw new ApiException(HttpStatus.UNAUTHORIZED, TwoFactorService.INVALID_CODE,
                    "Mã xác thực không đúng hoặc đã hết hạn.");
        }
        auditRecorder.record(AuditEntry.selfAction(AuditAction.LOGIN_SUCCEEDED, user));
        return tokenFor(user);
    }

    /** @return người dùng đã xác minh mật khẩu và đang hoạt động */
    private User authenticate(AuthDtos.LoginRequest req) {
        User existing = userRepo.findByUsername(req.username()).orElse(null);
        // Tài khoản LOCAL luôn dùng mật khẩu nội bộ, kể cả khi danh bạ bật hoặc hỏng —
        // admin không bao giờ bị khoá ngoài, và người trùng tên trong danh bạ không
        // chiếm được tài khoản (FR-009).
        boolean useDirectory = ldapProps.enabled()
                && (existing == null || existing.isLdapAccount());
        User user = useDirectory
                ? ldapLoginService.authenticate(req.username(), req.password())
                : verifyLocalPassword(existing, req.password());
        // Kiểm tra SAU khi mật khẩu đã đúng: người đã chứng minh sở hữu tài khoản
        // thì nói rõ lý do bị chặn là đúng, và cũng không lộ thông tin cho người lạ
        // dò tài khoản.
        requireActiveAccount(user);
        return user;
    }

    private User verifyLocalPassword(User user, String password) {
        if (user == null) {
            hasher.spendMatchTime(password);
            throw ApiException.unauthorized(INVALID_CREDENTIALS_MESSAGE);
        }
        if (!hasher.matches(password, user.passwordHash())) {
            throw ApiException.unauthorized(INVALID_CREDENTIALS_MESSAGE);
        }
        return user;
    }

    /**
     * Xoay vòng refresh token trong cùng phiên: mã phiên giữ nguyên nên access token mới
     * vẫn bị kiểm như cũ, và việc gia hạn không chiếm thêm suất thiết bị nào.
     *
     * <p>Nhận cả token LIỀN TRƯỚC của phiên (V86): máy gửi nó nghĩa là phản hồi của lượt
     * xoay vòng gần nhất chưa từng về tới máy. Trả 401 lúc đó là đá người dùng ra màn đăng
     * nhập chỉ vì một lần mất mạng — và để lại một phiên mồ côi chiếm suất thiết bị.
     */
    @Transactional
    public AuthDtos.AuthResponse refresh(AuthDtos.RefreshRequest req) {
        String presentedToken = req.refreshToken();
        var current = refreshTokenRepo.findByToken(presentedToken);
        if (current.isPresent()) {
            return renewSession(current.get(), newToken ->
                    refreshTokenRepo.rotate(presentedToken, newToken, refreshTokenExpiry()));
        }

        var lostRotation = refreshTokenRepo.findByPreviousToken(presentedToken).orElseThrow(() -> {
            log.info("Refresh bị từ chối: token không thuộc phiên nào (đã đăng xuất, đã hết hạn hoặc cũ hơn token liền trước)");
            return invalidRefreshToken();
        });
        var response = renewSession(lostRotation, newToken ->
                refreshTokenRepo.replaceCurrentToken(lostRotation, newToken, refreshTokenExpiry()));
        log.warn("Refresh bằng token liền trước — máy chưa nhận được lượt xoay vòng gần nhất, đã cấp lại: user={} session={}",
                lostRotation.getUserId(), lostRotation.getSessionId());
        return response;
    }

    /**
     * Cấp cặp token mới cho một phiên còn dùng được.
     *
     * @param replaceToken đổi refresh token của phiên sang token mới; {@code false} khi
     *        một lượt refresh song song (hoặc lượt đá phiên) vừa đi trước.
     */
    private AuthDtos.AuthResponse renewSession(RefreshTokenEntity session, Predicate<String> replaceToken) {
        requireRenewable(session);
        var user = userRepo.findById(session.getUserId())
                .orElseThrow(() -> ApiException.unauthorized("User not found"));

        // Chốt chặn thứ hai cho tài khoản bị khoá: lúc khoá đã xoá refresh token,
        // nhưng thiết bị nào vừa kịp lấy token mới trước đó cũng phải dừng ở đây.
        requireActiveAccount(user);

        String newRefreshToken = newRefreshToken();
        if (!replaceToken.test(newRefreshToken)) {
            // App chỉ refresh một luồng mỗi lần, nên dòng này mà xuất hiện thì trên máy có
            // hai nơi cùng refresh (nhiều isolate / tiến trình) — một nguyên nhân mất phiên khác.
            log.info("Refresh bị từ chối: một lượt refresh song song đã đổi token của phiên trước user={} session={}",
                    session.getUserId(), session.getSessionId());
            throw invalidRefreshToken();
        }
        return authResponse(user, session.getSessionId(), newRefreshToken);
    }

    private void requireRenewable(RefreshTokenEntity session) {
        if (session.getExpiresAt().isBefore(Instant.now())) {
            refreshTokenRepo.delete(session);
            log.info("Refresh bị từ chối: phiên đã hết hạn user={} session={}",
                    session.getUserId(), session.getSessionId());
            throw invalidRefreshToken();
        }
        if (session.isRevoked()) {
            log.info("Refresh bị từ chối: phiên đã bị đá ({}) user={} session={}",
                    session.getRevokedReason(), session.getUserId(), session.getSessionId());
            throw invalidRefreshToken();
        }
    }

    @Transactional
    public void logout(String refreshToken) {
        refreshTokenRepo.deleteByToken(refreshToken);
    }

    @Transactional
    public AuthDtos.AuthResponse changePassword(String userId, AuthDtos.ChangePasswordRequest req) {
        User user = userRepo.findById(userId)
                .orElseThrow(() -> ApiException.notFound("User not found"));
        requirePasswordManagedLocally(user);
        if (!hasher.matches(req.oldPassword(), user.passwordHash())) {
            throw ApiException.badRequest("INVALID_PASSWORD", "Mật khẩu hiện tại không chính xác");
        }
        // Chính chủ vừa đặt mật khẩu nên cờ "buộc đổi" (nếu có) được gỡ ở đây, và
        // token phát lại bên dưới cũng không còn mang claim chặn.
        userRepo.updatePassword(userId, hasher.hash(req.newPassword()), false);
        // Đổi mật khẩu là cắt đứt mọi phiên mở bằng mật khẩu cũ — kể cả trên thiết bị
        // người dùng không còn cầm. Phải chạy TRƯỚC tokenFor: mốc thu hồi cắt xuống
        // giây nên token phát sau đó sống, phát trước đó thì chết.
        sessionRevoker.revokeAllSessions(userId, SessionRevocationReason.PASSWORD_CHANGED);
        auditRecorder.record(AuditEntry.selfAction(AuditAction.PASSWORD_CHANGED, user));
        return tokenFor(userRepo.findById(userId).orElseThrow());
    }

    /**
     * @throws ApiException 403 {@code ACCOUNT_DEACTIVATED} khi tài khoản đã bị admin khoá.
     *         Access token đã phát cũng không dùng được nữa —
     *         {@link AccountStatusEnforcementFilter} chặn chúng ở mọi request khác.
     */
    private void requireActiveAccount(User user) {
        if (!user.isActive()) {
            throw ApiException.forbidden(ACCOUNT_DEACTIVATED_CODE,
                    "Tài khoản đã bị khoá. Vui lòng liên hệ quản trị viên.");
        }
    }

    /**
     * @throws ApiException 400 {@code PASSWORD_MANAGED_BY_LDAP} — mật khẩu tài khoản danh bạ
     *         chỉ đổi được ở hệ thống của công ty (FR-014).
     */
    public static void requirePasswordManagedLocally(User user) {
        if (user.isLdapAccount()) {
            throw ApiException.badRequest(LdapErrorCodes.PASSWORD_MANAGED_BY_LDAP,
                    "Mật khẩu tài khoản này do hệ thống của công ty quản lý. Vui lòng đổi mật khẩu ở đó.");
        }
    }

    /** Mở một phiên đăng nhập mới (một thiết bị mới), đẩy phiên lâu không dùng nhất ra nếu đã đủ suất. */
    private AuthDtos.AuthResponse tokenFor(User user) {
        refreshTokenRepo.lockSessionsOf(user.id());
        evictLeastRecentlyUsedSessionsBeyondLimit(user.id());

        String sessionId = UUID.randomUUID().toString();
        String refreshToken = newRefreshToken();
        refreshTokenRepo.saveNewSession(sessionId, refreshToken, user.id(), refreshTokenExpiry());
        return authResponse(user, sessionId, refreshToken);
    }

    /**
     * Chừa đúng một suất cho phiên sắp mở. Phiên bị đẩy chết ngay — filter tra mã phiên
     * ở mỗi request, không đợi access token của nó hết hạn.
     *
     * <p>Đẩy phiên lâu không gia hạn nhất chứ không phải phiên đăng nhập sớm nhất: máy
     * đăng nhập lâu nhất thường là máy dùng hằng ngày (máy tính để bàn), còn phiên bỏ dở
     * (cài lại app, máy mất token) thì không bao giờ gia hạn nữa.
     */
    private void evictLeastRecentlyUsedSessionsBeyondLimit(String userId) {
        List<RefreshTokenEntity> activeSessions = refreshTokenRepo.findActiveSessionsOf(userId);
        int excess = activeSessions.size() - jwt.maxDevices() + 1;
        if (excess <= 0) return;
        List<String> evictedSessionIds = activeSessions.stream()
                .limit(excess)
                .map(RefreshTokenEntity::getSessionId)
                .toList();
        sessionRevoker.revokeSessions(userId, evictedSessionIds, SessionRevocationReason.DEVICE_LIMIT_REACHED);
    }

    private AuthDtos.AuthResponse authResponse(User user, String sessionId, String refreshToken) {
        var token = jwt.issue(user.id(), user.username(), user.mustChangePassword(),
                twoFactorService.isEnrollmentRequired(user), sessionId);
        return new AuthDtos.AuthResponse(
                token,
                jwt.ttlSeconds(),
                refreshToken,
                jwt.refreshTokenTtlSeconds(),
                UserDto.from(user, avatarProps.publicBaseUrl())
        );
    }

    private static ApiException invalidRefreshToken() {
        return ApiException.unauthorized(INVALID_REFRESH_TOKEN_MESSAGE);
    }

    private static String newRefreshToken() {
        return UUID.randomUUID().toString().replace("-", "");
    }

    private Instant refreshTokenExpiry() {
        return Instant.now().plus(jwt.refreshTokenTtlSeconds(), ChronoUnit.SECONDS);
    }
}
