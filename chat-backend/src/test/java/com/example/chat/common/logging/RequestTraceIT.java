package com.example.chat.common.logging;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Mã truy vết chỉ có ích khi người dùng cuối nhìn thấy được nó: nó phải nằm cả ở
 * header lẫn body lỗi, để người báo lỗi chỉ cần đọc lại một chuỗi ngắn là người
 * vận hành grep ra đúng chuỗi log của request đó.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Mã truy vết trên response thật")
class RequestTraceIT {

    private static final String ULID_PATTERN = "[0-9A-HJKMNP-TV-Z]{26}";

    @Autowired private MockMvc mvc;

    @Nested
    @DisplayName("Header X-Request-Id")
    class TraceHeader {

        @Test
        @DisplayName("Request bất kỳ → response mang X-Request-Id dạng ULID")
        void anyRequest_responseCarriesGeneratedTraceId() throws Exception {
            mvc.perform(get("/api/health"))
                    .andExpect(header().string(RequestTrace.HEADER, matchesPattern(ULID_PATTERN)));
        }

        @Test
        @DisplayName("Client tự gửi X-Request-Id hợp lệ → server dùng lại đúng mã đó")
        void requestWithClientTraceId_serverEchoesSameId() throws Exception {
            mvc.perform(get("/api/health").header(RequestTrace.HEADER, "phien-dieu-tra-01"))
                    .andExpect(header().string(RequestTrace.HEADER, "phien-dieu-tra-01"));
        }

        @Test
        @DisplayName("Client gửi mã chứa ký tự xuống dòng → server thay bằng mã sạch")
        void requestWithTaintedTraceId_serverReplacesIt() throws Exception {
            mvc.perform(get("/api/health").header(RequestTrace.HEADER, "abc def"))
                    .andExpect(header().string(RequestTrace.HEADER, matchesPattern(ULID_PATTERN)));
        }
    }

    @Nested
    @DisplayName("Body lỗi")
    class ErrorBody {

        @Test
        @DisplayName("Gọi API khi chưa đăng nhập → 401 kèm traceId khớp header")
        void unauthenticatedRequest_errorBodyCarriesTraceId() throws Exception {
            mvc.perform(get("/api/conversations").header(RequestTrace.HEADER, "loi-401-cua-toi"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(header().string(RequestTrace.HEADER, "loi-401-cua-toi"))
                    .andExpect(jsonPath("$.traceId").value("loi-401-cua-toi"));
        }
    }
}
