package com.example.chat.user;

import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

/**
 * Chốt "chỉ admin đang hoạt động mới được làm" dùng chung cho quản trị nhân sự,
 * nhật ký kiểm toán và quản trị 2FA.
 */
@Component
public class AdminAccessGuard {

    private final UserRepository users;

    public AdminAccessGuard(UserRepository users) {
        this.users = users;
    }

    /** @throws ApiException 401 khi thiếu token, 403 khi người gọi không phải admin đang hoạt động */
    public void requireActiveAdmin(String callerUserId) {
        if (callerUserId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        boolean isActiveAdmin = users.findById(callerUserId)
                .map(caller -> caller.isAdmin() && caller.isActive())
                .orElse(false);
        if (!isActiveAdmin) {
            throw ApiException.forbidden("FORBIDDEN",
                    "Chỉ tài khoản quản trị mới có quyền thực hiện hành động này.");
        }
    }
}
