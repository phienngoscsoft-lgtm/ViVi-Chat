package com.example.chat.auth;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import jakarta.servlet.FilterChain;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockHttpServletRequest;
import org.springframework.mock.web.MockHttpServletResponse;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;

class AuthEnforcementFilterTest {

    private AuthEnforcementFilter filter;
    private FilterChain chain;

    @BeforeEach
    void setUp() {
        var mapper = new ObjectMapper().registerModule(new JavaTimeModule());
        filter = new AuthEnforcementFilter(mapper);
        chain = mock(FilterChain.class);
    }

    @Test
    void auth_endpoints_pass_through_without_token() throws Exception {
        var req = new MockHttpServletRequest("POST", "/api/auth/login");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, times(1)).doFilter(req, res);
        assertThat(res.getStatus()).isEqualTo(200);
    }

    @Test
    void auth_register_passes_through_without_token() throws Exception {
        var req = new MockHttpServletRequest("POST", "/api/auth/register");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, times(1)).doFilter(req, res);
    }

    @Test
    void protected_endpoint_without_userId_returns_401() throws Exception {
        var req = new MockHttpServletRequest("GET", "/api/me");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, never()).doFilter(req, res);
        assertThat(res.getStatus()).isEqualTo(401);
        assertThat(res.getContentType()).startsWith("application/json");
        assertThat(res.getContentAsString()).contains("UNAUTHENTICATED");
    }

    @Test
    void protected_endpoint_with_userId_attribute_passes_through() throws Exception {
        var req = new MockHttpServletRequest("GET", "/api/me");
        req.setAttribute(AuthFilter.USER_ID_ATTR, "u_abc123def456");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, times(1)).doFilter(req, res);
    }

    @Test
    void chat_endpoint_without_token_returns_401() throws Exception {
        var req = new MockHttpServletRequest("POST", "/api/chat/dm/peer/messages");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        assertThat(res.getStatus()).isEqualTo(401);
    }

    @Test
    void health_endpoint_passes_through_without_token() throws Exception {
        // Ứng dụng khách gọi điểm chẩn đoán này đúng lúc phiên đăng nhập cũng
        // không dùng được, nên nó không được đòi token.
        var req = new MockHttpServletRequest("GET", "/api/health");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, times(1)).doFilter(req, res);
        assertThat(res.getStatus()).isEqualTo(200);
    }

    @Test
    void non_api_paths_pass_through() throws Exception {
        var req = new MockHttpServletRequest("GET", "/actuator/health");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, times(1)).doFilter(req, res);
    }

    @Test
    void root_path_passes_through() throws Exception {
        var req = new MockHttpServletRequest("GET", "/");
        var res = new MockHttpServletResponse();

        filter.doFilter(req, res, chain);

        verify(chain, times(1)).doFilter(req, res);
    }
}
