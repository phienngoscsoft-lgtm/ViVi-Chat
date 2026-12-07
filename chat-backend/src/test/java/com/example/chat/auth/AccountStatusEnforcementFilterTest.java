package com.example.chat.auth;

import com.example.chat.user.AccountStatus;
import com.example.chat.user.AccountStatusCache;
import com.example.chat.user.SessionRevocationReason;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("Chặn request mang token đã mất giá trị (AccountStatusEnforcementFilter)")
class AccountStatusEnforcementFilterTest {

    private static final String DEACTIVATED_USER_ID = "u_locked_alice";
    private static final String ACTIVE_USER_ID = "u_active_bob";
    private static final String PASSWORD_RESET_USER_ID = "u_reset_carol";
    private static final String PASSWORD_CHANGED_USER_ID = "u_changed_dave";
    /** Bị thu hồi trước V68 — chưa có lý do đi kèm. */
    private static final String LEGACY_REVOKED_USER_ID = "u_legacy_erin";

    /** Mốc thu hồi phiên của carol — mọi token phát trước thời điểm này đã chết. */
    private static final Instant SESSIONS_VALID_FROM =
            Instant.parse("2026-09-20T03:00:00Z").truncatedTo(ChronoUnit.SECONDS);

    /** Phiên của bob bị đẩy ra vì bob vừa đăng nhập máy thứ N+1. */
    private static final String EVICTED_SESSION_ID = "sess-bob-old-laptop";
    private static final Instant EVICTED_AT = Instant.parse("2026-09-28T02:15:00Z");
    /** Phiên bob tự đăng xuất — không còn dòng nào trong DB. */
    private static final String LOGGED_OUT_SESSION_ID = "sess-bob-logged-out";
    private static final String LIVE_SESSION_ID = "sess-bob-phone";

    private AccountStatusEnforcementFilter filter;
    private AccountStatusCache accountStatusCache;
    private LoginSessionStatusCache loginSessionStatusCache;
    private FilterChain chain;

    @BeforeEach
    void setUp() {
        accountStatusCache = mock(AccountStatusCache.class);
        when(accountStatusCache.statusOf(anyString())).thenReturn(AccountStatus.ACTIVE);
        when(accountStatusCache.statusOf(DEACTIVATED_USER_ID))
                .thenReturn(new AccountStatus(Instant.parse("2026-09-19T10:00:00Z"), null, null));
        when(accountStatusCache.statusOf(PASSWORD_RESET_USER_ID))
                .thenReturn(new AccountStatus(null, SESSIONS_VALID_FROM, SessionRevocationReason.PASSWORD_RESET));
        when(accountStatusCache.statusOf(PASSWORD_CHANGED_USER_ID))
                .thenReturn(new AccountStatus(null, SESSIONS_VALID_FROM, SessionRevocationReason.PASSWORD_CHANGED));
        when(accountStatusCache.statusOf(LEGACY_REVOKED_USER_ID))
                .thenReturn(new AccountStatus(null, SESSIONS_VALID_FROM, null));

        loginSessionStatusCache = mock(LoginSessionStatusCache.class);
        when(loginSessionStatusCache.statusOf(anyString())).thenReturn(LoginSessionStatus.ACTIVE);
        when(loginSessionStatusCache.statusOf(EVICTED_SESSION_ID)).thenReturn(new LoginSessionStatus(
                false, SessionRevocationReason.DEVICE_LIMIT_REACHED, EVICTED_AT));
        when(loginSessionStatusCache.statusOf(LOGGED_OUT_SESSION_ID)).thenReturn(LoginSessionStatus.GONE);

        filter = new AccountStatusEnforcementFilter(
                accountStatusCache,
                loginSessionStatusCache,
                // Như ObjectMapper của Spring Boot: thời điểm ra chuỗi ISO-8601, không ra số.
                new ObjectMapper().registerModule(new JavaTimeModule())
                        .disable(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS));
        chain = mock(FilterChain.class);
    }

    @Nested
    @DisplayName("Tài khoản đã bị khoá")
    class DeactivatedAccount {

        @Test
        @DisplayName("Gọi API thường bằng access token còn hạn → 403 ACCOUNT_DEACTIVATED")
        void protectedEndpoint_deactivatedUser_returns403() throws Exception {
            var req = requestAs("GET", "/api/conversations", DEACTIVATED_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, never()).doFilter(req, res);
            assertThat(res.getStatus()).isEqualTo(403);
            assertThat(res.getContentType()).startsWith("application/json");
            assertThat(res.getContentAsString()).contains(AccountStatusEnforcementFilter.ERROR_CODE);
        }

        @Test
        @DisplayName("Đăng xuất vẫn đi qua được → client dọn sạch phiên trên máy")
        void logout_deactivatedUser_passesThrough() throws Exception {
            var req = requestAs("POST", "/api/auth/logout", DEACTIVATED_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }

        @Test
        @DisplayName("Làm mới token đi qua được → AuthService tự trả mã lỗi của nó")
        void refresh_deactivatedUser_passesThrough() throws Exception {
            var req = requestAs("POST", "/api/auth/refresh", DEACTIVATED_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }
    }

    @Nested
    @DisplayName("Phiên đã bị thu hồi (mật khẩu vừa được đặt lại)")
    class RevokedSession {

        @Test
        @DisplayName("Token phát trước lúc đặt lại mật khẩu → 403 SESSION_REVOKED")
        void protectedEndpoint_tokenIssuedBeforeReset_returns403() throws Exception {
            var req = requestAs("GET", "/api/conversations", PASSWORD_RESET_USER_ID);
            req.setAttribute(AuthFilter.ISSUED_AT_ATTR, SESSIONS_VALID_FROM.minusSeconds(1));
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, never()).doFilter(req, res);
            assertThat(res.getStatus()).isEqualTo(403);
            assertThat(res.getContentAsString())
                    .contains(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE);
        }

        @Test
        @DisplayName("Token phát lại ngay trong cùng giây với mốc thu hồi → vẫn đi tiếp")
        void protectedEndpoint_tokenIssuedSameSecondAsRevocation_passesThrough() throws Exception {
            // `iat` của JWT chỉ có độ phân giải giây: nếu chặn cả trường hợp bằng nhau
            // thì token phát ngay sau khi chính chủ đổi mật khẩu sẽ tự chết.
            var req = requestAs("GET", "/api/conversations", PASSWORD_RESET_USER_ID);
            req.setAttribute(AuthFilter.ISSUED_AT_ATTR, SESSIONS_VALID_FROM);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }

        @Test
        @DisplayName("Token phát sau lúc đặt lại mật khẩu → đi tiếp bình thường")
        void protectedEndpoint_tokenIssuedAfterReset_passesThrough() throws Exception {
            var req = requestAs("GET", "/api/conversations", PASSWORD_RESET_USER_ID);
            req.setAttribute(AuthFilter.ISSUED_AT_ATTR, SESSIONS_VALID_FROM.plusSeconds(30));
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }

        @Test
        @DisplayName("Token không mang `iat` → không chứng minh được là mới, vẫn bị chặn")
        void protectedEndpoint_tokenWithoutIssuedAt_returns403() throws Exception {
            var req = requestAs("GET", "/api/conversations", PASSWORD_RESET_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, never()).doFilter(req, res);
            assertThat(res.getContentAsString())
                    .contains(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE);
        }

        @Test
        @DisplayName("Đăng nhập lại (POST /api/auth/login) không bị mốc thu hồi chặn")
        void login_afterRevocation_passesThrough() throws Exception {
            var req = requestAs("POST", "/api/auth/login", PASSWORD_RESET_USER_ID);
            req.setAttribute(AuthFilter.ISSUED_AT_ATTR, SESSIONS_VALID_FROM.minusSeconds(60));
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }
    }

    @Nested
    @DisplayName("Thân lỗi 403 SESSION_REVOKED nói rõ vì sao")
    class RevokedSessionBody {

        @Test
        @DisplayName("Admin đặt lại mật khẩu → revocationReason PASSWORD_RESET + revokedAt đúng mốc thu hồi")
        void adminReset_bodyCarriesReasonAndRevokedAt() throws Exception {
            var res = revokedResponseFor(PASSWORD_RESET_USER_ID);

            assertThat(res.getContentAsString())
                    .contains("\"revocationReason\":\"PASSWORD_RESET\"")
                    .contains("\"revokedAt\":\"" + SESSIONS_VALID_FROM + "\"")
                    .contains("mật khẩu mới");
        }

        @Test
        @DisplayName("Chính chủ đổi mật khẩu → lời nhắn khuyên báo quản trị viên nếu không phải mình")
        void passwordChanged_messageWarnsAboutAccountTakeover() throws Exception {
            var res = revokedResponseFor(PASSWORD_CHANGED_USER_ID);

            assertThat(res.getContentAsString())
                    .contains("\"revocationReason\":\"PASSWORD_CHANGED\"")
                    .contains("Nếu không phải bạn đổi");
        }

        @Test
        @DisplayName("Thu hồi trước V68 (chưa lưu lý do) → vẫn 403 SESSION_REVOKED với lời nhắn chung")
        void legacyRevocation_withoutReason_usesGenericMessage() throws Exception {
            var res = revokedResponseFor(LEGACY_REVOKED_USER_ID);

            assertThat(res.getStatus()).isEqualTo(403);
            assertThat(res.getContentAsString())
                    .contains(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE)
                    .contains("\"revocationReason\":null")
                    .contains("Phiên đăng nhập này đã kết thúc");
        }

        private MockHttpServletResponse revokedResponseFor(String userId) throws Exception {
            var req = requestAs("GET", "/api/conversations", userId);
            req.setAttribute(AuthFilter.ISSUED_AT_ATTR, SESSIONS_VALID_FROM.minusSeconds(1));
            var res = new MockHttpServletResponse();
            filter.doFilter(req, res, chain);
            return res;
        }
    }

    @Nested
    @DisplayName("Riêng phiên này đã bị đá (vượt giới hạn thiết bị)")
    class EvictedSession {

        @Test
        @DisplayName("Access token còn hạn của phiên bị đẩy ra → 403 SESSION_REVOKED, lý do DEVICE_LIMIT_REACHED")
        void protectedEndpoint_evictedSession_returns403WithReason() throws Exception {
            var req = requestInSession(EVICTED_SESSION_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, never()).doFilter(req, res);
            assertThat(res.getStatus()).isEqualTo(403);
            assertThat(res.getContentAsString())
                    .contains(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE)
                    .contains("\"revocationReason\":\"DEVICE_LIMIT_REACHED\"")
                    .contains("\"revokedAt\":\"" + EVICTED_AT + "\"")
                    .contains("thiết bị khác");
        }

        @Test
        @DisplayName("Phiên không còn trong DB (đã đăng xuất) → 403 SESSION_REVOKED với lời nhắn chung")
        void protectedEndpoint_sessionGone_returns403Generic() throws Exception {
            var req = requestInSession(LOGGED_OUT_SESSION_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, never()).doFilter(req, res);
            assertThat(res.getContentAsString())
                    .contains("\"revocationReason\":null")
                    .contains("Phiên đăng nhập này đã kết thúc");
        }

        @Test
        @DisplayName("Phiên còn sống của cùng người dùng → đi tiếp bình thường")
        void protectedEndpoint_liveSession_passesThrough() throws Exception {
            var req = requestInSession(LIVE_SESSION_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }

        @Test
        @DisplayName("Token phát trước V79 (không có mã phiên) → không tra phiên, đi tiếp")
        void protectedEndpoint_tokenWithoutSessionId_skipsSessionCheck() throws Exception {
            var req = requestAs("GET", "/api/conversations", ACTIVE_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
            verify(loginSessionStatusCache, never()).statusOf(anyString());
        }

        @Test
        @DisplayName("Máy bị đá vẫn gọi được /api/auth/logout → client dọn phiên sạch sẽ")
        void logout_evictedSession_passesThrough() throws Exception {
            var req = requestAs("POST", "/api/auth/logout", ACTIVE_USER_ID);
            req.setAttribute(AuthFilter.SESSION_ID_ATTR, EVICTED_SESSION_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }

        private MockHttpServletRequest requestInSession(String sessionId) {
            var req = requestAs("GET", "/api/conversations", ACTIVE_USER_ID);
            req.setAttribute(AuthFilter.SESSION_ID_ATTR, sessionId);
            return req;
        }
    }

    @Nested
    @DisplayName("Request không phải của người bị chặn")
    class Passthrough {

        @Test
        @DisplayName("Tài khoản đang hoạt động → đi tiếp bình thường")
        void protectedEndpoint_activeUser_passesThrough() throws Exception {
            var req = requestAs("GET", "/api/conversations", ACTIVE_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
            assertThat(res.getStatus()).isEqualTo(200);
        }

        @Test
        @DisplayName("Request chưa xác thực → không hỏi trạng thái, để AuthEnforcementFilter lo")
        void anonymousRequest_doesNotQueryStatus() throws Exception {
            var req = new MockHttpServletRequest("POST", "/api/auth/login");
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
            verify(accountStatusCache, never()).statusOf(anyString());
        }

        @Test
        @DisplayName("Đường ngoài /api/ → không thuộc phạm vi xác thực app")
        void nonApiPath_passesThrough() throws Exception {
            var req = requestAs("GET", "/actuator/health", DEACTIVATED_USER_ID);
            var res = new MockHttpServletResponse();

            filter.doFilter(req, res, chain);

            verify(chain, times(1)).doFilter(req, res);
        }
    }

    private MockHttpServletRequest requestAs(String method, String path, String userId) {
        var req = new MockHttpServletRequest(method, path);
        req.setAttribute(AuthFilter.USER_ID_ATTR, userId);
        return req;
    }
}
