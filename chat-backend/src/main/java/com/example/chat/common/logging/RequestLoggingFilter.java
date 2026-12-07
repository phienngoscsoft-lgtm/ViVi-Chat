package com.example.chat.common.logging;

import com.example.chat.auth.AuthFilter;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import java.io.IOException;
import java.util.concurrent.TimeUnit;

/**
 * Ghi đúng một dòng log cho mỗi request ở biên HTTP và mở phiên {@link RequestTrace}.
 *
 * <p>Đứng trước cả filter license (@Order(5)) và xác thực (@Order(10)) để request
 * bị chặn ngay từ cổng cũng có dấu vết — đó thường là loại sự cố khó đoán nhất.
 *
 * <p>Chỉ ghi method + path + status + thời gian + userId. Cố ý KHÔNG ghi body,
 * header hay query string: query của tìm kiếm chứa từ khoá người dùng gõ, header
 * chứa token — đều thuộc diện cấm log theo SEC-06.
 */
@Component
@Order(1)
public class RequestLoggingFilter extends OncePerRequestFilter {

    private static final Logger log = LoggerFactory.getLogger(RequestLoggingFilter.class);

    private static final String START_NANOS_ATTR = RequestLoggingFilter.class.getName() + ".startNanos";
    private static final String TRACE_ID_ATTR = RequestLoggingFilter.class.getName() + ".traceId";

    private final LoggingProperties props;

    public RequestLoggingFilter(LoggingProperties props) {
        this.props = props;
    }

    /**
     * Các controller trả {@code Mono} (gửi tin nhắn, typing…) kết thúc ở vòng async
     * dispatch; không chạy lại filter ở vòng đó thì status và thời gian ghi được
     * luôn là của lúc request mới rời servlet thread, tức là sai.
     */
    @Override
    protected boolean shouldNotFilterAsyncDispatch() {
        return false;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest req, HttpServletResponse res, FilterChain chain)
            throws ServletException, IOException {
        var traceId = beginOrResumeTrace(req);
        var startNanos = startNanosOf(req);
        res.setHeader(RequestTrace.HEADER, traceId);
        try {
            chain.doFilter(req, res);
        } finally {
            if (req.isAsyncStarted()) {
                carryOverToAsyncDispatch(req, traceId, startNanos);
            } else {
                logAccess(req, res, elapsedMillis(startNanos));
            }
            RequestTrace.clear();
        }
    }

    private String beginOrResumeTrace(HttpServletRequest req) {
        if (req.getAttribute(TRACE_ID_ATTR) instanceof String carriedOver) {
            RequestTrace.resume(carriedOver);
            return carriedOver;
        }
        return RequestTrace.begin(req.getHeader(RequestTrace.HEADER));
    }

    private long startNanosOf(HttpServletRequest req) {
        if (req.getAttribute(START_NANOS_ATTR) instanceof Long carriedOver) {
            return carriedOver;
        }
        return System.nanoTime();
    }

    private void carryOverToAsyncDispatch(HttpServletRequest req, String traceId, long startNanos) {
        req.setAttribute(TRACE_ID_ATTR, traceId);
        req.setAttribute(START_NANOS_ATTR, startNanos);
    }

    private long elapsedMillis(long startNanos) {
        return TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startNanos);
    }

    private void logAccess(HttpServletRequest req, HttpServletResponse res, long durationMs) {
        var path = req.getRequestURI();
        // Đường dẫn bị loại trừ vẫn có traceId và header trả về — chỉ không tốn
        // một dòng log, vì chúng bị gọi liên tục theo nhịp chứ không theo thao tác.
        if (props.isExcluded(path)) {
            return;
        }
        var status = res.getStatus();
        var method = req.getMethod();
        var userId = userIdOf(req);

        if (status >= 500) {
            log.error("{} {} → {} ({}ms) user={}", method, path, status, durationMs, userId);
        } else if (status >= 400) {
            log.warn("{} {} → {} ({}ms) user={}", method, path, status, durationMs, userId);
        } else if (durationMs >= props.slowRequestMs()) {
            log.warn("{} {} → {} ({}ms, CHẬM) user={}", method, path, status, durationMs, userId);
        } else {
            log.info("{} {} → {} ({}ms) user={}", method, path, status, durationMs, userId);
        }
    }

    private String userIdOf(HttpServletRequest req) {
        return req.getAttribute(AuthFilter.USER_ID_ATTR) instanceof String userId ? userId : "-";
    }
}
