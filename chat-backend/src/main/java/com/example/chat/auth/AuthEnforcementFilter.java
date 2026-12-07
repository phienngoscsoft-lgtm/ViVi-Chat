package com.example.chat.auth;

import com.example.chat.appupdate.AppUpdateController;
import com.example.chat.common.ApiError;
import com.example.chat.health.ServerHealthController;
import com.example.chat.userdata.UserDataController;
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

@Component
@Order(20)
public class AuthEnforcementFilter extends OncePerRequestFilter {

    private final ObjectMapper objectMapper;

    public AuthEnforcementFilter(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        if (CorsUtils.isPreFlightRequest(req)) {
            chain.doFilter(req, res);
            return;
        }

        String path = req.getRequestURI();

        if (isWhitelisted(path)) {
            chain.doFilter(req, res);
            return;
        }

        Object userId = req.getAttribute(AuthFilter.USER_ID_ATTR);
        if (userId == null) {
            writeUnauthorized(res);
            return;
        }

        chain.doFilter(req, res);
    }

    private boolean isWhitelisted(String path) {
        if (path == null) return true;
        if (!path.startsWith("/api/")) return true;
        if (path.startsWith("/api/auth/")) return true;
        // Điểm chẩn đoán kết nối phải trả lời được cả khi chưa đăng nhập —
        // xem ServerHealthController.
        if (path.equals(ServerHealthController.PATH)) return true;
        // Feature 017 — webhook LiveKit không mang app JWT; tự xác thực bằng
        // chữ ký HS256 + sha256(body) trong LivekitWebhookController.
        if (path.equals("/api/livekit/webhook")) return true;
        // Kiểm tra phiên bản phải trả lời được khi chưa đăng nhập: app quá cũ cần
        // hiện thông báo "buộc cập nhật" ngay ở màn đăng nhập.
        if (path.equals(AppUpdateController.LATEST_VERSION_PATH)) return true;
        // Feature 045 — link tải bản xuất dữ liệu tự mang chữ ký ngắn hạn trong đường dẫn
        // (bộ tải tệp của app không gắn header Authorization).
        if (path.startsWith(UserDataController.EXPORT_DOWNLOAD_PREFIX)) return true;
        return false;
    }

    private void writeUnauthorized(HttpServletResponse res) throws IOException {
        res.setStatus(HttpStatus.UNAUTHORIZED.value());
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.setCharacterEncoding("UTF-8");
        var body = ApiError.of("UNAUTHENTICATED", "Missing or invalid token");
        res.getWriter().write(objectMapper.writeValueAsString(body));
    }
}
