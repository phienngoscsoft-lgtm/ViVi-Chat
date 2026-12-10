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
    USER_REACTIVATED,
    // Feature 043 — xác thực 2 lớp
    TWO_FACTOR_ENABLED,
    TWO_FACTOR_DISABLED,
    TWO_FACTOR_RESET,
    TWO_FACTOR_RECOVERY_CODE_USED,
    // Feature 044 — chính sách lưu giữ tin nhắn (hệ thống tự xoá, không có người làm)
    MESSAGES_EXPIRED,
    // Feature 045 — dữ liệu người dùng
    USER_DATA_EXPORTED,
    USER_DATA_ERASED,
    // Feature 048 — lấp chỗ sót của thao tác quản trị
    AUDIT_LOG_VIEWED,
    APP_RELEASE_PUBLISHED,
    ADMIN_ACCESS_DENIED
}
