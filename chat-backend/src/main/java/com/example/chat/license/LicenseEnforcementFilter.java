package com.example.chat.license;

import com.example.chat.common.ApiError;
import com.example.chat.health.ServerHealthController;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.core.annotation.Order;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;

/**
 * Khoá toàn bộ API khi bản quyền không còn hiệu lực.
 *
 * <p>Đứng trước cả filter xác thực (@Order(10)) để câu trả lời là như nhau dù
 * người dùng đã đăng nhập hay chưa — kể cả `/api/auth/login`. Nhờ vậy ứng dụng
 * hiển thị được đúng lý do ngay từ màn hình đăng nhập, thay vì để người dùng
 * đoán mò trước một lỗi kết nối.
 */
@Component
@Order(5)
public class LicenseEnforcementFilter extends OncePerRequestFilter {

    public static final String LICENSE_LOCKED_CODE = "LICENSE_EXPIRED";

    private static final String API_PATH_PREFIX = "/api/";

    private final LicenseCheckerService licenseChecker;
    private final ObjectMapper objectMapper;

    public LicenseEnforcementFilter(LicenseCheckerService licenseChecker, ObjectMapper objectMapper) {
        this.licenseChecker = licenseChecker;
        this.objectMapper = objectMapper;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        // Chỉ chặn API nghiệp vụ. Actuator (cổng quản trị) vẫn phải trả lời được
        // để đội vận hành biết máy chủ còn sống và vì sao đang khoá.
        if (!request.getRequestURI().startsWith(API_PATH_PREFIX)) return true;
        // Điểm chẩn đoán kết nối trả lời "máy chủ còn sống hay không" — câu hỏi
        // đó độc lập với bản quyền. Chặn nó sẽ khiến ứng dụng khách kết luận sai
        // là mạng người dùng có vấn đề, trong khi lý do thật là license hết hạn
        // (đã được báo riêng qua mã LICENSE_EXPIRED của các API nghiệp vụ).
        return request.getRequestURI().equals(ServerHealthController.PATH);
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        String lockReason = licenseChecker.lockReason().orElse(null);
        if (lockReason == null) {
            chain.doFilter(req, res);
            return;
        }

        res.setStatus(HttpStatus.FORBIDDEN.value());
        res.setContentType(MediaType.APPLICATION_JSON_VALUE);
        res.setCharacterEncoding("UTF-8");
        objectMapper.writeValue(res.getOutputStream(), ApiError.of(LICENSE_LOCKED_CODE, userFacingMessage()));
    }

    /**
     * Lý do kỹ thuật đầy đủ chỉ nằm trong log máy chủ. Người dùng cuối nhận một
     * câu duy nhất, không lộ tên khách hàng hay mốc thời gian của license.
     */
    private String userFacingMessage() {
        return "Bản quyền hệ thống đã hết hạn. Vui lòng liên hệ quản trị viên hệ thống để gia hạn.";
    }
}
