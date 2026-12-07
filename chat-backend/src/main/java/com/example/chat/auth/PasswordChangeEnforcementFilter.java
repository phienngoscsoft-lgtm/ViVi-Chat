package com.example.chat.auth;

import com.example.chat.appupdate.AppUpdateController;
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
 * Chặn người dùng đang mang mật khẩu tạm (do admin đặt hộ) dùng phần còn lại của app
 * cho tới khi họ tự đổi mật khẩu.
 *
 * <p>Đây là chốt chặn THẬT của luồng "buộc đổi mật khẩu" — client cũng có màn hình
 * chặn riêng nhưng đó chỉ là trải nghiệm; một client bị sửa vẫn không đi vòng được
 * qua filter này.
 *
 * <p>Chạy sau {@link AuthEnforcementFilter} (@Order(20)) nên tới đây request chắc
 * chắn đã có token hợp lệ.
 */
@Component
@Order(25)
public class PasswordChangeEnforcementFilter extends OncePerRequestFilter {

    public static final String ERROR_CODE = "PASSWORD_CHANGE_REQUIRED";

    private final ObjectMapper objectMapper;

    public PasswordChangeEnforcementFilter(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        if (CorsUtils.isPreFlightRequest(req)
                || !Boolean.TRUE.equals(req.getAttribute(AuthFilter.MUST_CHANGE_PASSWORD_ATTR))
                || isAllowedWhilePasswordExpired(req.getRequestURI())) {
            chain.doFilter(req, res);
            return;
        }

        res.setStatus(HttpStatus.FORBIDDEN.value());
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.setCharacterEncoding("UTF-8");
        var body = ApiError.of(ERROR_CODE,
                "Mật khẩu hiện tại do quản trị viên cấp. Vui lòng đổi mật khẩu trước khi tiếp tục.");
        res.getWriter().write(objectMapper.writeValueAsString(body));
    }

    /**
     * Vừa đủ để người dùng đổi được mật khẩu: nhóm {@code /api/auth/**} (đổi mật khẩu,
     * làm mới token, đăng xuất) và {@code /api/me} để client biết mình là ai mà hiển thị.
     * Kèm kiểm tra phiên bản — app quá cũ vẫn phải báo được cho người đang kẹt ở màn
     * đổi mật khẩu, nếu không họ chỉ thấy lỗi mà không biết vì sao.
     */
    private boolean isAllowedWhilePasswordExpired(String path) {
        if (path == null || !path.startsWith("/api/")) return true;
        return path.startsWith("/api/auth/")
                || path.equals("/api/me")
                || path.equals(AppUpdateController.LATEST_VERSION_PATH);
    }
}
