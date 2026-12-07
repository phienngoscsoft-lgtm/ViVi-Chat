package com.example.chat.common.logging;

import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("RequestTrace — mã truy vết của một request")
class RequestTraceTest {

    @AfterEach
    void clearMdc() {
        RequestTrace.clear();
    }

    @Nested
    @DisplayName("Làm sạch mã client gửi lên")
    class Sanitize {

        @Test
        @DisplayName("Mã gồm chữ, số, gạch ngang và gạch dưới → giữ nguyên")
        void sanitize_allowedCharacters_keepsValue() {
            assertThat(RequestTrace.sanitize("web-01_ABC123")).isEqualTo("web-01_ABC123");
        }

        @Test
        @DisplayName("Mã có ký tự xuống dòng → bỏ, tránh dựng dòng log giả")
        void sanitize_newlineInjection_returnsNull() {
            var logInjection = "abc\n2026-08-10 00:00:00 ERROR dòng log giả";

            assertThat(RequestTrace.sanitize(logInjection)).isNull();
        }

        @Test
        @DisplayName("Mã dài quá 64 ký tự → bỏ, chặn phình dòng log")
        void sanitize_tooLong_returnsNull() {
            assertThat(RequestTrace.sanitize("a".repeat(65))).isNull();
        }

        @Test
        @DisplayName("Mã rỗng, toàn khoảng trắng hoặc null → bỏ")
        void sanitize_blankOrNull_returnsNull() {
            assertThat(RequestTrace.sanitize("")).isNull();
            assertThat(RequestTrace.sanitize("   ")).isNull();
            assertThat(RequestTrace.sanitize(null)).isNull();
        }
    }

    @Nested
    @DisplayName("Mở và đóng phiên truy vết")
    class Lifecycle {

        @Test
        @DisplayName("Không có mã từ client → tự sinh ULID 26 ký tự")
        void begin_withoutClientId_generatesUlid() {
            var traceId = RequestTrace.begin(null);

            assertThat(traceId).hasSize(26);
            assertThat(RequestTrace.current()).isEqualTo(traceId);
        }

        @Test
        @DisplayName("Client gửi mã hợp lệ → dùng lại để nối các request cùng thao tác")
        void begin_withValidClientId_reusesIt() {
            var traceId = RequestTrace.begin("dieu-tra-loi-goi-01");

            assertThat(traceId).isEqualTo("dieu-tra-loi-goi-01");
        }

        @Test
        @DisplayName("Client gửi mã bẩn → bỏ qua và sinh mã mới")
        void begin_withTaintedClientId_generatesFresh() {
            var traceId = RequestTrace.begin("xin chào\ncó ký tự lạ");

            assertThat(traceId).hasSize(26).doesNotContain("\n");
        }

        @Test
        @DisplayName("Sau clear() → không còn mã nào sót lại trên luồng")
        void clear_afterBegin_removesTraceId() {
            RequestTrace.begin(null);

            RequestTrace.clear();

            assertThat(RequestTrace.current()).isNull();
        }
    }
}
