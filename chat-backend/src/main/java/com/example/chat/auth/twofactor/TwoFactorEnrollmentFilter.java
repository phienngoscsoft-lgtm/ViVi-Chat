package com.example.chat.auth.twofactor;

import com.example.chat.appupdate.AppUpdateController;
import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiError;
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

/**
 * Feature 043 — chính sách bắt buộc 2FA ({@code app.two-factor.enforcement}): người
 * chưa bật chỉ được làm đúng việc thiết lập, như cách {@code PasswordChangeEnforcementFilter}
 * chặn người mang mật khẩu tạm. Màn chặn ở app chỉ là trải nghiệm; đây là chốt thật.
 *
 * <p>Cờ đi theo claim {@code tfs} của token: bật 2FA xong client gọi
 * {@code /api/auth/refresh} là có token không còn cờ.
 */
@Component
@Order(26)
public class TwoFactorEnrollmentFilter extends OncePerRequestFilter {

    public static final String ERROR_CODE = "TWO_FACTOR_SETUP_REQUIRED";

    private final ObjectMapper objectMapper;

    public TwoFactorEnrollmentFilter(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        if (CorsUtils.isPreFlightRequest(req)
                || !Boolean.TRUE.equals(req.getAttribute(AuthFilter.TWO_FACTOR_SETUP_REQUIRED_ATTR))
                || isAllowedBeforeEnrollment(req.getRequestURI())) {
            chain.doFilter(req, res);
            return;
        }
        res.setStatus(HttpStatus.FORBIDDEN.value());
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.setCharacterEncoding("UTF-8");
        var body = ApiError.of(ERROR_CODE,
                "Công ty yêu cầu bật xác thực 2 lớp trước khi tiếp tục sử dụng ứng dụng.");
        res.getWriter().write(objectMapper.writeValueAsString(body));
    }

    /** Đăng nhập/làm mới/đăng xuất, biết mình là ai, thiết lập 2FA, và kiểm tra phiên bản app. */
    private static boolean isAllowedBeforeEnrollment(String path) {
        if (path == null || !path.startsWith("/api/")) return true;
        return path.startsWith("/api/auth/")
                || path.equals("/api/me")
                || path.startsWith(TwoFactorController.SELF_SERVICE_PATH)
                || path.equals(AppUpdateController.LATEST_VERSION_PATH);
    }
}
