package com.example.chat.chat.message.format;

import com.example.chat.chat.message.format.MessageTextFormat.ListType;
import com.example.chat.chat.message.format.MessageTextFormat.TextColor;
import com.example.chat.chat.message.format.MessageTextFormat.TextSize;
import com.example.chat.chat.message.format.TextFormatDto.ListLineDto;
import com.example.chat.chat.message.format.TextFormatDto.SpanDto;
import com.example.chat.common.ApiException;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DisplayName("TextFormatSanitizer — lọc định dạng chữ trước khi lưu (feature 040)")
class TextFormatSanitizerTest {

    private static final int MAX_SPANS = 3;
    private static final int MAX_LIST_LINES = 2;

    private final TextFormatSanitizer sanitizer =
            new TextFormatSanitizer(new MessageFormatProperties(MAX_SPANS, MAX_LIST_LINES));

    private static SpanDto bold(int start, int end) {
        return new SpanDto(start, end, true, null, null, null, null, null, null);
    }

    private static TextFormatDto formatOf(List<SpanDto> spans, List<ListLineDto> lists) {
        return new TextFormatDto(1, spans, lists);
    }

    @Nested
    @DisplayName("Định dạng hợp lệ")
    class Valid {

        @Test
        @DisplayName("Đoạn đậm + màu + cỡ và một dòng danh sách → giữ nguyên, quy ra enum")
        void shouldKeepAllStyles_whenFormatIsValid() {
            // given
            var text = "Họp gấp\n• Báo cáo";
            var span = new SpanDto(0, 7, true, null, true, null, null, "lg", "red");
            var listLine = new ListLineDto(1, "bullet", 1);

            // when
            var result = sanitizer.sanitize(formatOf(List.of(span), List.of(listLine)), text);

            // then
            assertThat(result.spans()).hasSize(1);
            var kept = result.spans().get(0);
            assertThat(kept.b()).isTrue();
            assertThat(kept.u()).isTrue();
            assertThat(kept.i()).as("cờ không gửi thì lưu null cho JSON gọn").isNull();
            assertThat(kept.size()).isEqualTo(TextSize.LARGE);
            assertThat(kept.color()).isEqualTo(TextColor.RED);
            assertThat(result.lists()).singleElement()
                    .satisfies(line -> {
                        assertThat(line.line()).isEqualTo(1);
                        assertThat(line.type()).isEqualTo(ListType.BULLET);
                        assertThat(line.level()).isEqualTo(1);
                    });
        }

        @Test
        @DisplayName("Đoạn gửi lộn thứ tự → được sắp tăng dần theo vị trí")
        void shouldSortSpans_whenSentOutOfOrder() {
            var result = sanitizer.sanitize(formatOf(List.of(bold(4, 6), bold(0, 2)), null), "abcdefgh");

            assertThat(result.spans()).extracting(MessageTextFormat.Span::s).containsExactly(0, 4);
        }
    }

    @Nested
    @DisplayName("Đoạn kiểu chữ sai bị bỏ, chữ vẫn lưu")
    class InvalidSpans {

        @Test
        @DisplayName("Vị trí vượt độ dài chữ, âm, hoặc rỗng → bỏ đoạn đó")
        void shouldDropSpan_whenOutOfRange() {
            var spans = List.of(bold(0, 99), bold(-1, 2), bold(3, 3), bold(1, 2));
            var roomyLimits = new TextFormatSanitizer(new MessageFormatProperties(10, 10));

            var result = roomyLimits.sanitize(formatOf(spans, null), "abcd");

            assertThat(result.spans()).extracting(MessageTextFormat.Span::s).containsExactly(1);
        }

        @Test
        @DisplayName("Đoạn chồng lên đoạn trước → giữ đoạn đến trước")
        void shouldDropLaterSpan_whenOverlapping() {
            var result = sanitizer.sanitize(formatOf(List.of(bold(0, 3), bold(2, 4)), null), "abcd");

            assertThat(result.spans()).extracting(MessageTextFormat.Span::e).containsExactly(3);
        }

        @Test
        @DisplayName("Màu/cỡ lạ → bỏ trường đó; không còn kiểu nào thì bỏ cả đoạn")
        void shouldDropUnknownColor_andEmptySpan() {
            var pinkOnly = new SpanDto(0, 2, null, null, null, null, null, null, "pink");
            var boldWithHugeSize = new SpanDto(2, 4, true, null, null, null, null, "xxl", null);

            var result = sanitizer.sanitize(formatOf(List.of(pinkOnly, boldWithHugeSize), null), "abcd");

            assertThat(result.spans()).singleElement().satisfies(span -> {
                assertThat(span.s()).isEqualTo(2);
                assertThat(span.size()).isNull();
                assertThat(span.b()).isTrue();
            });
        }

        @Test
        @DisplayName("Ranh giới cắt ngang emoji (cặp surrogate) → bỏ đoạn đó")
        void shouldDropSpan_whenSplittingSurrogatePair() {
            var text = "a😀b"; // 😀 chiếm 2 code unit ở vị trí 1..3

            var result = sanitizer.sanitize(formatOf(List.of(bold(0, 2)), null), text);

            assertThat(result).as("không còn gì để lưu, chữ không có cặp dấu").isNull();
        }
    }

    @Nested
    @DisplayName("Dòng danh sách sai bị bỏ")
    class InvalidListLines {

        @Test
        @DisplayName("Dòng ngoài số dòng, cấp ngoài 1..3, loại lạ, trùng dòng → bỏ")
        void shouldDropInvalidListLines() {
            var text = "• a\n• b";
            var lines = List.of(
                    new ListLineDto(5, "bullet", 1),
                    new ListLineDto(0, "bullet", 4),
                    new ListLineDto(0, "checkbox", 1),
                    new ListLineDto(1, "ordered", 2),
                    new ListLineDto(1, "bullet", 1));
            var properties = new MessageFormatProperties(MAX_SPANS, 10);

            var result = new TextFormatSanitizer(properties).sanitize(formatOf(null, lines), text);

            assertThat(result.lists()).singleElement().satisfies(line -> {
                assertThat(line.line()).isEqualTo(1);
                assertThat(line.type()).isEqualTo(ListType.ORDERED);
            });
        }
    }

    @Nested
    @DisplayName("Giới hạn khối lượng (FR-021)")
    class Limits {

        @Test
        @DisplayName("Số đoạn vượt trần → FORMAT_TOO_LARGE")
        void shouldReject_whenTooManySpans() {
            var spans = new ArrayList<SpanDto>();
            for (int i = 0; i <= MAX_SPANS; i++) spans.add(bold(i, i + 1));

            assertThatThrownBy(() -> sanitizer.sanitize(formatOf(spans, null), "abcdefgh"))
                    .isInstanceOf(ApiException.class)
                    .hasFieldOrPropertyWithValue("code", "FORMAT_TOO_LARGE");
        }

        @Test
        @DisplayName("Số dòng danh sách vượt trần → FORMAT_TOO_LARGE")
        void shouldReject_whenTooManyListLines() {
            var lines = List.of(new ListLineDto(0, "bullet", 1), new ListLineDto(1, "bullet", 1),
                    new ListLineDto(2, "bullet", 1));

            assertThatThrownBy(() -> sanitizer.sanitize(formatOf(null, lines), "a\nb\nc"))
                    .isInstanceOf(ApiException.class)
                    .hasFieldOrPropertyWithValue("code", "FORMAT_TOO_LARGE");
        }
    }

    @Nested
    @DisplayName("Không có gì để lưu")
    class Nothing {

        @Test
        @DisplayName("Format rỗng + chữ có cặp dấu cố ý giữ → lưu {v:1} để client không hiểu nhầm (FR-022)")
        void shouldKeepEmptyMarker_whenTextHasLiteralDelimiters() {
            var result = sanitizer.sanitize(new TextFormatDto(1, null, null), "Gõ *abc* để in đậm");

            assertThat(result).isNotNull();
            assertThat(result.isEmpty()).isTrue();
        }

        @Test
        @DisplayName("Format rỗng + chữ thường → không lưu gì (FR-023)")
        void shouldReturnNull_whenEmptyAndPlainText() {
            assertThat(sanitizer.sanitize(new TextFormatDto(1, null, null), "chào bạn")).isNull();
        }

        @Test
        @DisplayName("Phiên bản lạ, thiếu format hoặc chữ rỗng → không lưu gì")
        void shouldReturnNull_whenVersionUnknownOrNoText() {
            assertThat(sanitizer.sanitize(new TextFormatDto(2, List.of(bold(0, 1)), null), "ab")).isNull();
            assertThat(sanitizer.sanitize(null, "ab")).isNull();
            assertThat(sanitizer.sanitize(new TextFormatDto(1, List.of(bold(0, 1)), null), "  ")).isNull();
        }
    }
}
