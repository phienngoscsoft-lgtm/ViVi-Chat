package com.example.chat.user;

import com.example.chat.audit.AuditRecorder;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

/**
 * Chốt "chỉ admin đang hoạt động mới được làm" dùng chung cho mọi thao tác quản trị: nhân sự,
 * nhật ký kiểm toán, 2FA, dữ liệu người dùng, công bố bản phát hành.
 *
 * <p>Là chỗ DUY NHẤT kiểm quyền admin, nên cũng là chỗ ghi mọi lần bị từ chối vào nhật ký
 * kiểm toán (feature 048, FR-017) — không thao tác quản trị nào lọt khỏi dấu vết.
 */
@Component
public class AdminAccessGuard {

    private final UserRepository users;
    private final AuditRecorder auditRecorder;

    public AdminAccessGuard(UserRepository users, AuditRecorder auditRecorder) {
        this.users = users;
        this.auditRecorder = auditRecorder;
    }

    /**
     * @throws ApiException 401 khi thiếu token (không ghi nhật ký — chưa biết là ai), 403 khi người
     *                      gọi không phải admin đang hoạt động (ghi {@code ADMIN_ACCESS_DENIED})
     */
    public void requireActiveAdmin(String callerUserId) {
        if (callerUserId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        boolean isActiveAdmin = users.findById(callerUserId)
                .map(caller -> caller.isAdmin() && caller.isActive())
                .orElse(false);
        if (!isActiveAdmin) {
            auditRecorder.recordAdminAccessDenied(callerUserId);
            throw ApiException.forbidden("FORBIDDEN",
                    "Chỉ tài khoản quản trị mới có quyền thực hiện hành động này.");
        }
    }
}
