package com.example.chat.audit;

import com.example.chat.user.User;

/**
 * Nội dung một sự kiện do nơi phát sinh cung cấp. Thời điểm, IP và thiết bị do
 * {@link AuditRecorder} tự điền.
 *
 * <p>KHÔNG bao giờ đưa mật khẩu, token hay mật khẩu tạm vào {@code detail} (FR-003).
 *
 * @param actorUserId   người làm; null khi đăng nhập sai không xác định được tài khoản
 * @param actorUsername tên người làm tại thời điểm ghi, hoặc tên đã gõ khi đăng nhập sai
 */
public record AuditEntry(
        AuditAction action,
        AuditOutcome outcome,
        String actorUserId,
        String actorUsername,
        String targetUserId,
        String targetLabel,
        String detail
) {

    /** Người dùng tự làm việc gì đó với chính tài khoản của mình. */
    public static AuditEntry selfAction(AuditAction action, User user) {
        return new AuditEntry(action, AuditOutcome.SUCCESS, user.id(), user.username(),
                null, null, null);
    }

    /** Đăng nhập thất bại; {@code reasonCode} là mã lỗi API trả cho client. */
    public static AuditEntry loginFailed(String attemptedUsername, String reasonCode) {
        return new AuditEntry(AuditAction.LOGIN_FAILED, AuditOutcome.FAILURE, null, attemptedUsername,
                null, null, reasonCode);
    }

    /** Hệ thống tự làm theo chính sách (không có người làm, không có đối tượng là tài khoản). */
    public static AuditEntry systemAction(AuditAction action, String detail) {
        return new AuditEntry(action, AuditOutcome.SUCCESS, null, null, null, null, detail);
    }

    /** Admin thao tác thành công lên tài khoản {@code target}. */
    public static AuditEntry adminAction(AuditAction action, String adminUserId, User target, String detail) {
        return new AuditEntry(action, AuditOutcome.SUCCESS, adminUserId, null,
                target.id(), target.username(), detail);
    }
}
