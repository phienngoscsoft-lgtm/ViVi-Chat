package com.example.chat.auth;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * Filter cực gọn cho giai đoạn 1: đọc Bearer token, parse JWT, gắn userId vào request attribute.
 * KHÔNG block request thiếu token tại đây — việc đó do {@link AuthEnforcementFilter} (@Order(20)) đứng sau.
 */
@Component
@Order(10)
public class AuthFilter extends OncePerRequestFilter {

    public static final String USER_ID_ATTR = "userId";
    public static final String USERNAME_ATTR = "username";
    /** Đọc từ claim {@code mcp}; {@link PasswordChangeEnforcementFilter} (@Order(25)) dùng để chặn. */
    public static final String MUST_CHANGE_PASSWORD_ATTR = "mustChangePassword";
    /**
     * Thời điểm phát token ({@code iat}), kiểu {@link java.time.Instant}.
     * {@link AccountStatusEnforcementFilter} (@Order(22)) đối chiếu với mốc thu hồi
     * phiên để biết token này có còn giá trị không.
     */
    public static final String ISSUED_AT_ATTR = "tokenIssuedAt";

    /** Đọc từ claim {@code tfs}; {@code TwoFactorEnrollmentFilter} (@Order(26)) dùng để chặn. */
    public static final String TWO_FACTOR_SETUP_REQUIRED_ATTR = "twoFactorSetupRequired";
    /**
     * Mã phiên đăng nhập (claim {@code sid}); vắng mặt với token phát trước V79.
     * {@link AccountStatusEnforcementFilter} dùng để chặn phiên đã bị đá.
     */
    public static final String SESSION_ID_ATTR = "sessionId";

    private final AppJwtService jwt;

    public AuthFilter(AppJwtService jwt) {
        this.jwt = jwt;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        var auth = req.getHeader("Authorization");
        if (auth != null && auth.startsWith("Bearer ")) {
            var token = auth.substring("Bearer ".length()).trim();
            try {
                var claims = jwt.parse(token);
                req.setAttribute(USER_ID_ATTR, claims.getSubject());
                Object u = claims.get("u");
                if (u != null) req.setAttribute(USERNAME_ATTR, u.toString());
                if (Boolean.TRUE.equals(claims.get(AppJwtService.MUST_CHANGE_PASSWORD_CLAIM, Boolean.class))) {
                    req.setAttribute(MUST_CHANGE_PASSWORD_ATTR, Boolean.TRUE);
                }
                if (Boolean.TRUE.equals(claims.get(AppJwtService.TWO_FACTOR_SETUP_REQUIRED_CLAIM, Boolean.class))) {
                    req.setAttribute(TWO_FACTOR_SETUP_REQUIRED_ATTR, Boolean.TRUE);
                }
                var issuedAt = claims.getIssuedAt();
                if (issuedAt != null) req.setAttribute(ISSUED_AT_ATTR, issuedAt.toInstant());
                var sessionId = claims.get(AppJwtService.SESSION_ID_CLAIM, String.class);
                if (sessionId != null) req.setAttribute(SESSION_ID_ATTR, sessionId);
            } catch (IllegalArgumentException ignored) {
                // token sai → để controller xử lý 401 nếu cần
            }
        }
        chain.doFilter(req, res);
    }
}
