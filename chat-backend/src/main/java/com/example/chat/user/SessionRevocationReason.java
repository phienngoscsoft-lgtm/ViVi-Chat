package com.example.chat.user;

/**
 * Vì sao phiên đăng nhập bị thu hồi — mọi phiên của một người dùng (lưu ở
 * {@code users.sessions_revoked_reason}), hoặc một phiên riêng lẻ (lưu ở
 * {@code refresh_tokens.revoked_reason}, V79).
 *
 * <p>Được lưu cùng mốc thu hồi (V68) để thiết bị bị đăng xuất nói đúng chuyện gì vừa
 * xảy ra — "mật khẩu vừa bị đổi" và "quản trị viên đặt lại mật khẩu" dẫn tới hai
 * phản ứng khác hẳn nhau ở người dùng: một bên có thể là dấu hiệu bị chiếm tài khoản,
 * bên kia chỉ cần đăng nhập lại bằng mật khẩu mới.
 */
public enum SessionRevocationReason {

    /** Chính chủ tự đổi mật khẩu — kể cả lần đổi bắt buộc sau khi admin đặt lại. */
    PASSWORD_CHANGED,

    /** Admin đặt lại mật khẩu hộ, hoặc gõ mật khẩu mới khi sửa / mở khoá tài khoản. */
    PASSWORD_RESET,

    /** Admin khoá tài khoản. */
    ACCOUNT_DEACTIVATED,

    /**
     * Một phiên riêng lẻ bị đẩy ra vì tài khoản vừa đăng nhập trên thiết bị khác, vượt
     * {@code app.jwt.max-devices}. Chỉ ghi vào {@code refresh_tokens}, không bao giờ vào
     * {@code users}: các phiên còn lại vẫn sống.
     */
    DEVICE_LIMIT_REACHED;

    /**
     * Mật khẩu đổi mà chủ tài khoản không hay biết là dấu hiệu tài khoản bị chiếm, nên
     * đáng một push cảnh báo tới mọi máy của họ; máy bị đẩy vì vượt giới hạn thiết bị
     * cũng cần biết vì sao nó đột nhiên bị đăng xuất. Khoá tài khoản thì không: quyết
     * định đó cố ý im lặng, người bị khoá chỉ biết khi mở app.
     */
    public boolean warrantsOwnerAlert() {
        return this != ACCOUNT_DEACTIVATED;
    }
}
