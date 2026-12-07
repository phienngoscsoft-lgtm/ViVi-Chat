package com.example.chat.user;

import java.time.Instant;

/**
 * Hai điều kiện mà {@link com.example.chat.auth.AccountStatusEnforcementFilter} phải
 * biết ở mỗi request, gom vào một lần đọc DB duy nhất vì chúng luôn được hỏi cùng nhau.
 *
 * @param deactivatedAt      khác {@code null} = admin đã khoá tài khoản.
 * @param sessionsValidFrom  khác {@code null} = mọi access token phát trước mốc này
 *                           đã bị thu hồi (admin đặt lại mật khẩu hộ, hoặc chính chủ
 *                           đổi mật khẩu).
 * @param revocationReason   vì sao có mốc thu hồi đó; {@code null} với lần thu hồi
 *                           trước V68 — lúc ấy chưa lưu lý do.
 */
public record AccountStatus(Instant deactivatedAt, Instant sessionsValidFrom,
                            SessionRevocationReason revocationReason) {

    /** Trạng thái dùng cho user không tồn tại — "không tìm thấy" là việc của tầng nghiệp vụ. */
    public static final AccountStatus ACTIVE = new AccountStatus(null, null, null);

    public boolean deactivated() {
        return deactivatedAt != null;
    }

    /**
     * Token phát ra trước mốc thu hồi thì không còn giá trị.
     *
     * <p>{@code iat} trong JWT chỉ có độ phân giải giây, nên mốc thu hồi được cắt
     * xuống giây khi ghi (xem {@link UserRepository#revokeSessions(String, SessionRevocationReason)}) và so
     * sánh ở đây là "trước hẳn". Cặp quy ước đó giữ cho token phát lại ngay sau khi
     * thu hồi — trường hợp chính chủ đổi mật khẩu, token mới ra đời trong cùng giây —
     * vẫn sống. Cái giá là một khe hở đúng bằng phần lẻ của giây đó: token nào tình
     * cờ được phát trong cùng giây với thao tác thu hồi sẽ thoát. Chấp nhận được, vì
     * đường thu hồi của admin còn xoá refresh token và ngắt realtime kèm theo.
     */
    public boolean revokedTokenIssuedAt(Instant issuedAt) {
        if (sessionsValidFrom == null) return false;
        if (issuedAt == null) return true; // token không có `iat` → không chứng minh được là mới
        return issuedAt.isBefore(sessionsValidFrom);
    }
}
