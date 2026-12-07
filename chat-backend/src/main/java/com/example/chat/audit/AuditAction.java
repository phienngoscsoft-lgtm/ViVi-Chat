package com.example.chat.audit;

/**
 * Loại sự kiện kiểm toán (feature 042). Lưu dạng chuỗi trong {@code audit_events.action}
 * nên chỉ được THÊM giá trị mới, không đổi tên giá trị cũ — dòng cũ sẽ không đọc lại được.
 */
public enum AuditAction {
    LOGIN_SUCCEEDED,
    LOGIN_FAILED,
    PASSWORD_CHANGED,
    USER_CREATED,
    USER_UPDATED,
    USER_PASSWORD_RESET,
    USER_ROLE_CHANGED,
    USER_DEACTIVATED,
    USER_REACTIVATED
}
