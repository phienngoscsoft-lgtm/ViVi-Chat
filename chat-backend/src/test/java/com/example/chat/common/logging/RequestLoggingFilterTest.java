package com.example.chat.common.logging;

import ch.qos.logback.classic.Level;
import ch.qos.logback.classic.LoggerContext;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.core.read.ListAppender;
import com.example.chat.auth.AuthFilter;
import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.slf4j.LoggerFactory;
import org.springframework.mock.web.MockFilterChain;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Dòng access log là bằng chứng duy nhất còn lại khi sự cố xảy ra trên máy khách
 * hàng on-premise, nên các bài dưới đây khoá chặt hai điều: nó phải luôn được ghi
 * đúng mức, và nó tuyệt đối không được mang theo dữ liệu nhạy cảm (SEC-06).
 */
@DisplayName("RequestLoggingFilter — access log ở biên HTTP")
class RequestLoggingFilterTest {

    private static final long SLOW_THRESHOLD_MS = 1000;

    private RequestLoggingFilter filter;
    private ListAppender<ILoggingEvent> capturedLogs;
    private ch.qos.logback.classic.Logger filterLogger;

    @BeforeEach
    void setUp() {
        filter = new RequestLoggingFilter(
                new LoggingProperties(SLOW_THRESHOLD_MS, List.of("/api/health")));

        capturedLogs = new ListAppender<>();
        capturedLogs.setContext((LoggerContext) LoggerFactory.getILoggerFactory());
        capturedLogs.start();
        filterLogger = (ch.qos.logback.classic.Logger) LoggerFactory.getLogger(RequestLoggingFilter.class);
        filterLogger.addAppender(capturedLogs);
        filterLogger.setLevel(Level.INFO);
    }

    @AfterEach
    void tearDown() {
        filterLogger.detachAppender(capturedLogs);
        RequestTrace.clear();
    }

    @Nested
    @DisplayName("Mã truy vết")
    class Trace {

        @Test
        @DisplayName("Mỗi request → trả header X-Request-Id để người dùng báo lỗi kèm mã")
        void doFilter_anyRequest_setsRequestIdHeader() throws Exception {
            var res = new MockHttpServletResponse();

            filter.doFilter(getRequest("/api/conversations"), res, new MockFilterChain());

            assertThat(res.getHeader(RequestTrace.HEADER)).hasSize(26);
        }

        @Test
        @DisplayName("Trong lúc xử lý → traceId có sẵn cho mọi log phía dưới")
        void doFilter_duringChain_exposesTraceIdToDownstreamLogs() throws Exception {
            var res = new MockHttpServletResponse();
            var traceIdSeenByHandler = new String[1];
            FilterChain chain = (rq, rs) -> traceIdSeenByHandler[0] = RequestTrace.current();

            filter.doFilter(getRequest("/api/conversations"), res, chain);

            assertThat(traceIdSeenByHandler[0]).isEqualTo(res.getHeader(RequestTrace.HEADER));
        }

        @Test
        @DisplayName("Xử lý xong → dọn MDC để luồng tái dùng không mang mã request cũ")
        void doFilter_afterCompletion_clearsMdc() throws Exception {
            filter.doFilter(getRequest("/api/conversations"), new MockHttpServletResponse(), new MockFilterChain());

            assertThat(RequestTrace.current()).isNull();
        }
    }

    @Nested
    @DisplayName("Mức log theo kết quả request")
    class LogLevel {

        @Test
        @DisplayName("Request thành công → một dòng INFO kèm method, path, status, userId")
        void logAccess_successfulRequest_logsSingleInfoLine() throws Exception {
            var req = getRequest("/api/conversations");
            req.setAttribute(AuthFilter.USER_ID_ATTR, "01HZY7K8QW");

            filter.doFilter(req, new MockHttpServletResponse(), new MockFilterChain());

            assertThat(capturedLogs.list).hasSize(1);
            var event = capturedLogs.list.get(0);
            assertThat(event.getLevel()).isEqualTo(Level.INFO);
            assertThat(event.getFormattedMessage())
                    .contains("GET", "/api/conversations", "200", "user=01HZY7K8QW");
        }

        @Test
        @DisplayName("Response 4xx → WARN, vì đó là dấu hiệu client dùng sai hoặc bị chặn")
        void logAccess_clientError_logsWarn() throws Exception {
            var res = new MockHttpServletResponse();
            FilterChain chain = (rq, rs) -> ((MockHttpServletResponse) rs).setStatus(403);

            filter.doFilter(getRequest("/api/rooms/abc"), res, chain);

            assertThat(capturedLogs.list.get(0).getLevel()).isEqualTo(Level.WARN);
        }

        @Test
        @DisplayName("Response 5xx → ERROR")
        void logAccess_serverError_logsError() throws Exception {
            var res = new MockHttpServletResponse();
            FilterChain chain = (rq, rs) -> ((MockHttpServletResponse) rs).setStatus(500);

            filter.doFilter(getRequest("/api/messages"), res, chain);

            assertThat(capturedLogs.list.get(0).getLevel()).isEqualTo(Level.ERROR);
        }

        @Test
        @DisplayName("Request 200 nhưng chậm hơn ngưỡng → WARN kèm nhãn CHẬM")
        void logAccess_slowRequest_logsWarnWithSlowMarker() throws Exception {
            FilterChain slowChain = (rq, rs) -> sleepPastSlowThreshold();

            filter.doFilter(getRequest("/api/search"), new MockHttpServletResponse(), slowChain);

            var event = capturedLogs.list.get(0);
            assertThat(event.getLevel()).isEqualTo(Level.WARN);
            assertThat(event.getFormattedMessage()).contains("CHẬM");
        }

        @Test
        @DisplayName("Chưa đăng nhập → userId ghi '-' chứ không rỗng, để dòng log vẫn đọc được")
        void logAccess_anonymousRequest_logsDashAsUser() throws Exception {
            filter.doFilter(getRequest("/api/auth/login"), new MockHttpServletResponse(), new MockFilterChain());

            assertThat(capturedLogs.list.get(0).getFormattedMessage()).contains("user=-");
        }
    }

    @Nested
    @DisplayName("Không ghi dữ liệu nhạy cảm (SEC-06)")
    class SensitiveData {

        @Test
        @DisplayName("Query string chứa từ khoá tìm kiếm → không lọt vào dòng log")
        void logAccess_requestWithQueryString_omitsIt() throws Exception {
            var req = getRequest("/api/search");
            req.setQueryString("q=so-tai-khoan-cua-toi");

            filter.doFilter(req, new MockHttpServletResponse(), new MockFilterChain());

            assertThat(capturedLogs.list.get(0).getFormattedMessage())
                    .as("query string có thể chứa nội dung người dùng gõ")
                    .doesNotContain("so-tai-khoan-cua-toi");
        }

        @Test
        @DisplayName("Header Authorization → không lọt vào dòng log")
        void logAccess_requestWithBearerToken_omitsIt() throws Exception {
            var req = getRequest("/api/conversations");
            req.addHeader("Authorization", "Bearer token-that-must-not-be-logged");

            filter.doFilter(req, new MockHttpServletResponse(), new MockFilterChain());

            assertThat(capturedLogs.list.get(0).getFormattedMessage())
                    .doesNotContain("token-that-must-not-be-logged");
        }
    }

    @Nested
    @DisplayName("Đường dẫn loại trừ")
    class ExcludedPaths {

        @Test
        @DisplayName("/api/health bị client gọi theo nhịp → không ghi log, tránh trôi log thật")
        void doFilter_excludedPath_writesNoLogLine() throws Exception {
            filter.doFilter(getRequest("/api/health"), new MockHttpServletResponse(), new MockFilterChain());

            assertThat(capturedLogs.list).isEmpty();
        }

        @Test
        @DisplayName("/api/health vẫn nhận traceId + header, để lỗi ở đó vẫn truy được")
        void doFilter_excludedPath_stillCarriesTraceId() throws Exception {
            var res = new MockHttpServletResponse();

            filter.doFilter(getRequest("/api/health"), res, new MockFilterChain());

            assertThat(res.getHeader(RequestTrace.HEADER)).isNotBlank();
        }
    }

    @Nested
    @DisplayName("Request bất đồng bộ (controller trả Mono)")
    class AsyncRequests {

        @Test
        @DisplayName("Vòng đầu chưa xong → chưa ghi log, tránh báo status và thời gian sai")
        void doFilter_asyncStarted_defersLogging() throws Exception {
            var req = getRequest("/api/dm/send");
            FilterChain startsAsync = (rq, rs) -> ((MockHttpServletRequest) rq).startAsync();

            filter.doFilter(req, new MockHttpServletResponse(), startsAsync);

            assertThat(capturedLogs.list).isEmpty();
        }

        @Test
        @DisplayName("Vòng async dispatch → ghi đúng một dòng, giữ nguyên traceId của vòng đầu")
        void doFilter_asyncDispatch_logsOnceWithSameTraceId() throws Exception {
            var req = getRequest("/api/dm/send");
            var firstPassResponse = new MockHttpServletResponse();
            filter.doFilter(req, firstPassResponse, (rq, rs) -> ((MockHttpServletRequest) rq).startAsync());

            // vòng dispatch thứ hai: cùng request, Mono đã hoàn tất nên hết trạng thái async
            req.setAsyncStarted(false);
            var dispatchResponse = new MockHttpServletResponse();
            filter.doFilter(req, dispatchResponse, new MockFilterChain());

            assertThat(capturedLogs.list).hasSize(1);
            assertThat(dispatchResponse.getHeader(RequestTrace.HEADER))
                    .as("traceId phải xuyên suốt cả hai vòng dispatch")
                    .isEqualTo(firstPassResponse.getHeader(RequestTrace.HEADER));
        }
    }

    private MockHttpServletRequest getRequest(String path) {
        var req = new MockHttpServletRequest("GET", path);
        req.setRequestURI(path);
        req.setAsyncSupported(true);
        return req;
    }

    private void sleepPastSlowThreshold() {
        try {
            Thread.sleep(SLOW_THRESHOLD_MS + 50);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
