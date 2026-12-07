package com.example.chat.auth.twofactor;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.user.AdminAccessGuard;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** API xác thực 2 lớp (feature 043): tự quản lý ở {@code /api/me/two-factor}, admin gỡ hộ. */
@RestController
public class TwoFactorController {

    /** Đường dẫn gốc — {@link TwoFactorEnrollmentFilter} luôn cho đi qua để người bị buộc còn thiết lập được. */
    static final String SELF_SERVICE_PATH = "/api/me/two-factor";

    private final TwoFactorService twoFactorService;
    private final UserRepository users;
    private final AdminAccessGuard adminAccessGuard;

    public TwoFactorController(TwoFactorService twoFactorService,
                               UserRepository users,
                               AdminAccessGuard adminAccessGuard) {
        this.twoFactorService = twoFactorService;
        this.users = users;
        this.adminAccessGuard = adminAccessGuard;
    }

    @GetMapping(SELF_SERVICE_PATH)
    public TwoFactorDtos.Status status(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return twoFactorService.status(requireUser(userId));
    }

    @PostMapping(SELF_SERVICE_PATH + "/setup")
    public TwoFactorDtos.SetupResponse beginSetup(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return twoFactorService.beginSetup(requireUser(userId));
    }

    /** Sau bước này client nên gọi {@code /api/auth/refresh} để nhận token không còn cờ buộc thiết lập. */
    @PostMapping(SELF_SERVICE_PATH + "/enable")
    public TwoFactorDtos.RecoveryCodesResponse enable(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody TwoFactorDtos.CodeRequest req) {
        return new TwoFactorDtos.RecoveryCodesResponse(twoFactorService.confirmSetup(requireUser(userId), req.code()));
    }

    @PostMapping(SELF_SERVICE_PATH + "/disable")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void disable(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody TwoFactorDtos.CodeRequest req) {
        twoFactorService.disable(requireUser(userId), req.code());
    }

    /** Admin gỡ 2FA cho người mất điện thoại. */
    @DeleteMapping("/api/users/{userId}/two-factor")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resetByAdmin(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String callerUserId,
            @PathVariable("userId") String targetUserId) {
        adminAccessGuard.requireActiveAdmin(callerUserId);
        User target = users.findById(targetUserId)
                .orElseThrow(() -> ApiException.notFound("User not found"));
        twoFactorService.resetByAdmin(callerUserId, target);
    }

    private User requireUser(String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return users.findById(userId).orElseThrow(() -> ApiException.unauthorized("User not found"));
    }
}
