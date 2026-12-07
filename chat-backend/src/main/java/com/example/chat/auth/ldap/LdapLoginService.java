package com.example.chat.auth.ldap;

import com.example.chat.auth.AuthService;
import com.example.chat.common.ApiException;
import com.example.chat.license.LicenseSeatGuard;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import com.example.chat.user.UsernameTakenException;
import org.springframework.stereotype.Service;

/**
 * Đăng nhập bằng danh bạ công ty: xác thực qua {@link LdapAuthenticator}, rồi trả tài
 * khoản chat tương ứng — tạo mới ở lần đầu (FR-007), dùng lại ở các lần sau mà không
 * ghi đè hồ sơ (FR-008).
 *
 * <p>Chỉ được gọi cho tên chưa có tài khoản hoặc tài khoản nguồn LDAP; tài khoản LOCAL
 * luôn đi luồng mật khẩu nội bộ ở {@link AuthService} (FR-009).
 */
@Service
public class LdapLoginService {

    /** Không phải chuỗi BCrypt nên {@code PasswordHasher.matches} luôn trả false. */
    static final String UNUSABLE_PASSWORD_HASH = "!LDAP";

    private static final int MAX_DISPLAY_NAME_LENGTH = 128;
    private static final int MAX_PROFILE_FIELD_LENGTH = 255;

    private final LdapAuthenticator authenticator;
    private final UserRepository userRepo;
    private final LicenseSeatGuard licenseSeatGuard;

    public LdapLoginService(LdapAuthenticator authenticator,
                            UserRepository userRepo,
                            LicenseSeatGuard licenseSeatGuard) {
        this.authenticator = authenticator;
        this.userRepo = userRepo;
        this.licenseSeatGuard = licenseSeatGuard;
    }

    /**
     * @throws ApiException 401 sai thông tin (cùng message với đăng nhập nội bộ),
     *         403 {@code LDAP_ACCESS_DENIED}, 503 {@code LDAP_UNAVAILABLE}
     */
    public User authenticate(String username, String password) {
        // Java 17: chưa có switch theo kiểu cho sealed interface.
        LdapAuthResult result = authenticator.authenticate(username, password);
        if (result instanceof LdapAuthResult.Authenticated authenticated) {
            return findOrCreateUser(username, authenticated.identity());
        }
        if (result instanceof LdapAuthResult.NotInAllowedGroup) {
            throw ApiException.forbidden(LdapErrorCodes.ACCESS_DENIED,
                    "Tài khoản của bạn chưa được cấp quyền dùng ứng dụng. Vui lòng liên hệ quản trị viên.");
        }
        if (result instanceof LdapAuthResult.Unavailable) {
            throw ApiException.serviceUnavailable(LdapErrorCodes.UNAVAILABLE,
                    "Không kết nối được máy chủ xác thực của công ty. Vui lòng thử lại sau.");
        }
        throw invalidCredentials();
    }

    private User findOrCreateUser(String username, LdapIdentity identity) {
        User existing = userRepo.findByUsername(username).orElse(null);
        if (existing == null) {
            return createFromDirectory(username, identity);
        }
        if (!existing.isLdapAccount()) {
            // Một tài khoản nội bộ cùng tên vừa được tạo giữa lúc phân luồng và lúc này —
            // không bao giờ liên kết sang danh bạ.
            throw invalidCredentials();
        }
        return existing;
    }

    private User createFromDirectory(String username, LdapIdentity identity) {
        licenseSeatGuard.ensureSeatAvailable();
        try {
            return userRepo.saveLdapUser(
                    username,
                    UNUSABLE_PASSWORD_HASH,
                    truncate(identity.displayName() == null ? username : identity.displayName(),
                            MAX_DISPLAY_NAME_LENGTH),
                    truncate(identity.department(), MAX_PROFILE_FIELD_LENGTH),
                    truncate(identity.jobTitle(), MAX_PROFILE_FIELD_LENGTH),
                    truncate(identity.email(), MAX_PROFILE_FIELD_LENGTH));
        } catch (UsernameTakenException raceLost) {
            // Hai lượt đăng nhập đầu tiên chạy song song; giao dịch này đã hỏng sau lỗi
            // ràng buộc nên không đọc lại được — để người dùng bấm lại.
            throw ApiException.conflict("Tài khoản vừa được tạo ở một lượt đăng nhập khác. Vui lòng thử lại.");
        }
    }

    private static ApiException invalidCredentials() {
        return ApiException.unauthorized(AuthService.INVALID_CREDENTIALS_MESSAGE);
    }

    private static String truncate(String value, int maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
