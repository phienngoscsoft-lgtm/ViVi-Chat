package com.example.chat.auth;

import com.example.chat.avatar.AvatarProperties;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import com.example.chat.user.UserDto;
import com.example.chat.user.UserRepository;
import jakarta.validation.Valid;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api")
public class AuthController {

    private final AuthService authService;
    private final UserRepository userRepo;
    private final AvatarProperties avatarProps;

    @Value("${app.auth.allow-registration:false}")
    private boolean allowRegistration;

    @Value("${app.auth.registration-secret:}")
    private String registrationSecret;

    public AuthController(AuthService authService,
                          UserRepository userRepo,
                          AvatarProperties avatarProps) {
        this.authService = authService;
        this.userRepo = userRepo;
        this.avatarProps = avatarProps;
    }

    @PostMapping("/auth/register")
    @RateLimit(type = RateLimitType.IP, capacity = 5, refillTokens = 5, refillSeconds = 60)
    public AuthDtos.AuthResponse register(
            @RequestHeader(value = "X-Admin-Secret", required = false) String adminSecret,
            @Valid @RequestBody AuthDtos.RegisterRequest req) {
        if (!allowRegistration) {
            if (registrationSecret == null || registrationSecret.isBlank() || !registrationSecret.equals(adminSecret)) {
                throw ApiException.forbidden("REGISTRATION_DISABLED", "Tính năng tự đăng ký đã bị vô hiệu hóa.");
            }
        }
        return authService.register(req);
    }

    @PostMapping("/auth/login")
    @RateLimit(type = RateLimitType.IP, capacity = 5, refillTokens = 5, refillSeconds = 60)
    public AuthDtos.LoginResponse login(@Valid @RequestBody AuthDtos.LoginRequest req) {
        return authService.login(req);
    }

    /** Feature 043 — bước 2 đăng nhập cho tài khoản bật xác thực 2 lớp. */
    @PostMapping("/auth/login/two-factor")
    @RateLimit(type = RateLimitType.IP, capacity = 5, refillTokens = 5, refillSeconds = 60)
    public AuthDtos.AuthResponse loginTwoFactor(@Valid @RequestBody AuthDtos.TwoFactorLoginRequest req) {
        return authService.completeTwoFactorLogin(req);
    }

    @PostMapping("/auth/refresh")
    public AuthDtos.AuthResponse refresh(@Valid @RequestBody AuthDtos.RefreshRequest req) {
        return authService.refresh(req);
    }

    @PostMapping("/auth/logout")
    public void logout(@Valid @RequestBody AuthDtos.LogoutRequest req) {
        authService.logout(req.refreshToken());
    }

    @PutMapping("/auth/change-password")
    public AuthDtos.AuthResponse changePassword(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody AuthDtos.ChangePasswordRequest req) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return authService.changePassword(userId, req);
    }

    @GetMapping("/me")
    public UserDto me(@RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return userRepo.findById(userId)
                .map(u -> UserDto.from(u, avatarProps.publicBaseUrl()))
                .orElseThrow(() -> ApiException.notFound("User not found"));
    }
}
