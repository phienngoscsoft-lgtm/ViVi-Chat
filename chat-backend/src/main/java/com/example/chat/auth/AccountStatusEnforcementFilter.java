package com.example.chat.auth;

import com.example.chat.common.ApiError;
import com.example.chat.user.AccountStatus;
import com.example.chat.user.AccountStatusCache;
import com.example.chat.user.SessionRevocationReason;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.cors.CorsUtils;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.time.Instant;

/**
 * Chặn mọi request mang token đã mất giá trị — vì tài khoản bị admin khoá, vì mọi
 * phiên đã bị thu hồi sau khi mật khẩu được đặt lại, hoặc vì riêng phiên của token
 * này đã bị đá (tài khoản đăng nhập trên quá nhiều thiết bị).
 *
 * <p>Đây là thứ làm cho lời hứa "khoá / đặt lại mật khẩu là đăng xuất khỏi mọi thiết
 * bị" thành sự thật. Trước lớp này, cả hai thao tác chỉ xoá refresh token, mà access
 * token là JWT tự chứng thực nên thiết bị đang mở app vẫn gọi API bình thường tới hết
 * TTL — với cấu hình thật (7 ngày) nghĩa là còn dùng được cả tuần.
 *
 * <p>Chạy sau {@link AuthEnforcementFilter} (@Order(20)) nên tới đây request đã
 * chắc chắn có token hợp lệ, và trước {@link PasswordChangeEnforcementFilter}
 * (@Order(25)): token đã chết thì không việc gì phải đẩy chủ nhân nó vào màn đổi
 * mật khẩu nữa.
 */
@Component
@Order(22)
public class AccountStatusEnforcementFilter extends OncePerRequestFilter {

    public static final String ERROR_CODE = AuthService.ACCOUNT_DEACTIVATED_CODE;
    /** Token hợp lệ nhưng đã bị thu hồi — khác với khoá tài khoản ở chỗ đăng nhập lại là xong. */
    public static final String SESSION_REVOKED_CODE = "SESSION_REVOKED";

    private final AccountStatusCache accountStatusCache;
    private final LoginSessionStatusCache loginSessionStatusCache;
    private final ObjectMapper objectMapper;

    public AccountStatusEnforcementFilter(AccountStatusCache accountStatusCache,
                                          LoginSessionStatusCache loginSessionStatusCache,
                                          ObjectMapper objectMapper) {
        this.accountStatusCache = accountStatusCache;
        this.loginSessionStatusCache = loginSessionStatusCache;
        this.objectMapper = objectMapper;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        Object userId = req.getAttribute(AuthFilter.USER_ID_ATTR);
        if (CorsUtils.isPreFlightRequest(req)
                || userId == null
                || isAllowedWhileTokenDead(req.getRequestURI())) {
            chain.doFilter(req, res);
            return;
        }

        AccountStatus status = accountStatusCache.statusOf(userId.toString());
        if (status.deactivated()) {
            reject(res, ApiError.of(ERROR_CODE, "Tài khoản đã bị khoá. Vui lòng liên hệ quản trị viên."));
            return;
        }
        if (status.revokedTokenIssuedAt((Instant) req.getAttribute(AuthFilter.ISSUED_AT_ATTR))) {
            reject(res, SessionRevokedError.of(
                    revokedSessionMessage(status.revocationReason()),
                    status.revocationReason(),
                    status.sessionsValidFrom()));
            return;
        }
        // Sau kiểm tra tài khoản: đổi mật khẩu xoá luôn các phiên, và lúc đó lý do
        // đúng để báo là "mật khẩu đã đổi" chứ không phải "phiên không còn".
        LoginSessionStatus session = sessionStatusOf(req);
        if (!session.active()) {
            reject(res, SessionRevokedError.of(
                    revokedSessionMessage(session.revocationReason()),
                    session.revocationReason(),
                    session.revokedAt()));
            return;
        }
        chain.doFilter(req, res);
    }

    /** Token phát trước V79 không mang mã phiên — không có gì để kiểm, chúng tự hết hạn theo TTL. */
    private LoginSessionStatus sessionStatusOf(HttpServletRequest req) {
        Object sessionId = req.getAttribute(AuthFilter.SESSION_ID_ATTR);
        if (sessionId == null) return LoginSessionStatus.ACTIVE;
        return loginSessionStatusCache.statusOf(sessionId.toString());
    }

    /**
     * Lời nhắn cho thiết bị vừa bị đăng xuất. Hai lý do chính dẫn tới hai phản ứng
     * khác nhau: tự nhiên thấy mật khẩu bị đổi thì phải báo ngay (có thể là bị chiếm
     * tài khoản), còn admin đặt lại thì chỉ cần đăng nhập bằng mật khẩu mới.
     */
    static String revokedSessionMessage(SessionRevocationReason reason) {
        if (reason == SessionRevocationReason.PASSWORD_CHANGED) {
            return "Mật khẩu tài khoản vừa được đổi nên thiết bị này đã bị đăng xuất. "
                    + "Nếu không phải bạn đổi, hãy báo quản trị viên ngay.";
        }
        if (reason == SessionRevocationReason.PASSWORD_RESET) {
            return "Quản trị viên đã đặt lại mật khẩu của bạn nên thiết bị này đã bị đăng xuất. "
                    + "Vui lòng đăng nhập lại bằng mật khẩu mới.";
        }
        if (reason == SessionRevocationReason.DEVICE_LIMIT_REACHED) {
            return "Tài khoản của bạn vừa đăng nhập trên một thiết bị khác, vượt quá số thiết bị "
                    + "được dùng cùng lúc, nên thiết bị này đã bị đăng xuất.";
        }
        // Thu hồi trước V68 (chưa lưu lý do), token cũ còn sót sau khi tài khoản bị
        // khoá rồi được mở lại, hoặc phiên đã tự đăng xuất — không có gì cụ thể hơn để nói.
        return "Phiên đăng nhập này đã kết thúc. Vui lòng đăng nhập lại.";
    }

    private void reject(HttpServletResponse res, Object body) throws IOException {
        res.setStatus(HttpStatus.FORBIDDEN.value());
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.setCharacterEncoding("UTF-8");
        res.getWriter().write(objectMapper.writeValueAsString(body));
    }

    /**
     * Nhóm {@code /api/auth/**} đi tiếp để client vẫn đăng xuất sạch sẽ được —
     * và để {@code /api/auth/refresh} trả đúng mã lỗi của riêng nó
     * ({@link AuthService#ACCOUNT_DEACTIVATED_CODE}) thay vì bị chặn ở đây.
     * Đường ngoài {@code /api/} không thuộc phạm vi xác thực app.
     */
    private boolean isAllowedWhileTokenDead(String path) {
        if (path == null || !path.startsWith("/api/")) return true;
        return path.startsWith("/api/auth/");
    }
}
