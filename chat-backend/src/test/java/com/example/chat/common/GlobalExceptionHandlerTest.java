package com.example.chat.common;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("GlobalExceptionHandler — nội dung lỗi trả về cho client")
class GlobalExceptionHandlerTest {

    private final GlobalExceptionHandler handler = new GlobalExceptionHandler();

    @Nested
    @DisplayName("Lỗi ngoài dự kiến (Exception)")
    class UnexpectedFailure {

        @Test
        @DisplayName("Không lộ message của exception ra body, chỉ câu chung cho người dùng")
        void handleAny_technicalMessage_returnsGenericText() {
            // given — lỗi hạ tầng với message thuần kỹ thuật
            var databaseFailure = new IllegalStateException(
                    "could not execute statement; SQL [n/a]; constraint [messages_pkey]");

            // when
            var response = handler.handleAny(databaseFailure);

            // then
            assertThat(response.getStatusCode()).isEqualTo(HttpStatus.INTERNAL_SERVER_ERROR);
            var body = response.getBody();
            assertThat(body).isNotNull();
            assertThat(body.error()).isEqualTo("INTERNAL_ERROR");
            assertThat(body.message())
                    .as("người dùng cuối chỉ được thấy câu tiếng Việt bình thường")
                    .isEqualTo("Hệ thống đang gặp sự cố, vui lòng thử lại sau.");
            assertThat(body.message()).doesNotContain("SQL", "constraint", "statement");
        }

        @Test
        @DisplayName("Exception không có message → vẫn trả câu chung, không trả null")
        void handleAny_nullMessage_returnsGenericText() {
            var response = handler.handleAny(new NullPointerException());

            assertThat(response.getBody()).isNotNull();
            assertThat(response.getBody().message())
                    .isEqualTo("Hệ thống đang gặp sự cố, vui lòng thử lại sau.");
        }
    }

    @Nested
    @DisplayName("Lỗi nghiệp vụ (ApiException)")
    class BusinessFailure {

        @Test
        @DisplayName("Giữ nguyên message nghiệp vụ — đây là câu viết cho người dùng")
        void handleApi_businessMessage_isPreserved() {
            var ex = new ApiException(HttpStatus.CONFLICT, "CONFLICT", "Nhóm đã bị giải tán");

            var response = handler.handleApi(ex);

            assertThat(response.getStatusCode()).isEqualTo(HttpStatus.CONFLICT);
            assertThat(response.getBody()).isNotNull();
            assertThat(response.getBody().message()).isEqualTo("Nhóm đã bị giải tán");
        }
    }
}
