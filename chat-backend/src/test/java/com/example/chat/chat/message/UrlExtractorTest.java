package com.example.chat.chat.message;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Unit test cho {@link UrlExtractor} — Feature 013 LinkSection.
 * FR-024: hệ thống PHẢI tự động phát hiện URL https?:// trong text.
 */
@DisplayName("UrlExtractor — phát hiện URL trong text tin nhắn")
class UrlExtractorTest {

    @Nested
    @DisplayName("Trường hợp KHÔNG có URL (firstUrlIn trả null)")
    class NoUrl {

        @Test
        @DisplayName("Text null → null")
        void nullText() {
            assertThat(UrlExtractor.firstUrlIn(null)).isNull();
        }

        @Test
        @DisplayName("Text rỗng → null")
        void emptyText() {
            assertThat(UrlExtractor.firstUrlIn("")).isNull();
        }

        @Test
        @DisplayName("Text chỉ whitespace → null")
        void blankText() {
            assertThat(UrlExtractor.firstUrlIn("   \t\n  ")).isNull();
        }

        @Test
        @DisplayName("Tin nhắn không có scheme http(s) → null (FR-024: chỉ bắt https?://)")
        void noScheme() {
            // FR-024 — chỉ scheme http/https. www.* hoặc just-domain.com bị bỏ qua
            // vì gây quá nhiều false positive (xem research.md R2).
            assertThat(UrlExtractor.firstUrlIn("xem www.example.com nhé")).isNull();
            assertThat(UrlExtractor.firstUrlIn("github.com/anthropics")).isNull();
            assertThat(UrlExtractor.firstUrlIn("ftp://files.example.com")).isNull();
        }

        @Test
        @DisplayName("Tin nhắn chỉ có text thường → null")
        void plainText() {
            assertThat(UrlExtractor.firstUrlIn("Hello world, đi ăn không?")).isNull();
        }
    }

    @Nested
    @DisplayName("Trường hợp CÓ URL")
    class HasUrl {

        @Test
        @DisplayName("Tin chỉ có 1 URL https → trả nguyên URL đó")
        void singleHttpsUrl() {
            assertThat(UrlExtractor.firstUrlIn("https://github.com/anthropics"))
                    .isEqualTo("https://github.com/anthropics");
        }

        @Test
        @DisplayName("Tin chỉ có 1 URL http → trả nguyên URL")
        void singleHttpUrl() {
            assertThat(UrlExtractor.firstUrlIn("http://example.com"))
                    .isEqualTo("http://example.com");
        }

        @Test
        @DisplayName("URL nằm giữa câu → cắt sạch ở whitespace")
        void urlInMiddle() {
            assertThat(UrlExtractor.firstUrlIn("Xem cái này: https://flutter.dev đẹp quá"))
                    .isEqualTo("https://flutter.dev");
        }

        @Test
        @DisplayName("Nhiều URL → trả URL đầu tiên (FR-029)")
        void multipleUrls() {
            // FR-029 — Tin nhiều URL chỉ xuất hiện 1 lần trong section Link, đại
            // diện bằng URL đầu tiên.
            assertThat(UrlExtractor.firstUrlIn(
                    "Coi https://flutter.dev và https://dart.dev đi"))
                    .isEqualTo("https://flutter.dev");
        }

        @Test
        @DisplayName("URL có query + anchor → giữ nguyên")
        void urlWithQueryAndAnchor() {
            String url = "https://example.com/path?q=hello&page=2#section";
            assertThat(UrlExtractor.firstUrlIn("Tham khảo " + url + " nhé"))
                    .isEqualTo(url);
        }

        @Test
        @DisplayName("URL trong markdown link [text](url) → cắt ở dấu ')'")
        void urlInMarkdownLink() {
            // Edge case research.md R2: [Click](https://a.com) — regex \\)
            // cắt đúng trước ')'.
            assertThat(UrlExtractor.firstUrlIn("[Click](https://example.com)"))
                    .isEqualTo("https://example.com");
        }

        @Test
        @DisplayName("URL trong code block → vẫn bắt (quy tắc đơn giản, không parse markdown)")
        void urlInCodeBlock() {
            assertThat(UrlExtractor.firstUrlIn("```\nhttps://foo.com\n```"))
                    .isEqualTo("https://foo.com");
        }

        @Test
        @DisplayName("URL có scheme HTTPS chữ hoa → case-insensitive bắt được")
        void uppercaseScheme() {
            assertThat(UrlExtractor.firstUrlIn("Xem HTTPS://EXAMPLE.COM"))
                    .isEqualTo("HTTPS://EXAMPLE.COM");
        }

        @Test
        @DisplayName("containsUrl trả true khi có URL, false khi không")
        void containsUrlBoolean() {
            assertThat(UrlExtractor.containsUrl("không URL")).isFalse();
            assertThat(UrlExtractor.containsUrl("có https://a.com kìa")).isTrue();
        }
    }

    @Nested
    @DisplayName("domainOf — rút host từ URL cho LinkSection hiển thị")
    class DomainOf {

        @Test
        @DisplayName("URL chuẩn → trả host (loại 'www.' nếu có)")
        void plainHost() {
            assertThat(UrlExtractor.domainOf("https://github.com/anthropics"))
                    .isEqualTo("github.com");
            assertThat(UrlExtractor.domainOf("https://www.example.com/foo"))
                    .isEqualTo("example.com");
        }

        @Test
        @DisplayName("URL chỉ scheme + host → trả host")
        void hostOnly() {
            assertThat(UrlExtractor.domainOf("https://flutter.dev"))
                    .isEqualTo("flutter.dev");
        }

        @Test
        @DisplayName("URL null/rỗng → null")
        void nullOrBlank() {
            assertThat(UrlExtractor.domainOf(null)).isNull();
            assertThat(UrlExtractor.domainOf("")).isNull();
        }

        @Test
        @DisplayName("URL không hợp lệ → null (không throw)")
        void invalidUrl() {
            assertThat(UrlExtractor.domainOf("not a url")).isNull();
        }
    }
}
