package com.example.chat.chat.linkpreview;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.io.ByteArrayInputStream;
import java.io.InputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpHeaders;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

/**
 * Unit test {@link LinkPreviewFetcher} — tập trung parse OG metadata và
 * SSRF host gate. Test fetch HTTP thật chạy ở IT khác (cần network).
 */
@DisplayName("LinkPreviewFetcher — Feature 017")
class LinkPreviewFetcherTest {

    private final LinkPreviewFetcher fetcher = new LinkPreviewFetcher();

    @Nested
    @DisplayName("parseOgMetadata — trích Open Graph + fallback <title>")
    class ParseOg {

        @Test
        @DisplayName("HTML đầy đủ og:* → trả 4 field non-null")
        void fullOg() {
            String html = """
                <html><head>
                  <title>Page Title</title>
                  <meta property="og:title" content="Kouji Samurai">
                  <meta property="og:description" content="Construction theme">
                  <meta property="og:image" content="https://cdn.example.com/img.jpg">
                  <meta property="og:site_name" content="Themeforest">
                </head><body></body></html>
                """;
            var meta = fetcher.parseOgMetadata(html, "https://example.com");
            assertThat(meta).isNotNull();
            assertThat(meta.title()).isEqualTo("Kouji Samurai");
            assertThat(meta.description()).isEqualTo("Construction theme");
            assertThat(meta.imageUrl()).isEqualTo("https://cdn.example.com/img.jpg");
            assertThat(meta.siteName()).isEqualTo("Themeforest");
        }

        @Test
        @DisplayName("Không có og:title → fallback <title>")
        void titleFallback() {
            String html = """
                <html><head>
                  <title>Page Title</title>
                </head></html>
                """;
            var meta = fetcher.parseOgMetadata(html, "https://example.com");
            assertThat(meta).isNotNull();
            assertThat(meta.title()).isEqualTo("Page Title");
            assertThat(meta.description()).isNull();
            assertThat(meta.imageUrl()).isNull();
            assertThat(meta.siteName()).isNull();
        }

        @Test
        @DisplayName("Không có og:description → fallback <meta name=description>")
        void descriptionFallback() {
            String html = """
                <html><head>
                  <title>T</title>
                  <meta name="description" content="Plain description">
                </head></html>
                """;
            var meta = fetcher.parseOgMetadata(html, "https://example.com");
            assertThat(meta).isNotNull();
            assertThat(meta.description()).isEqualTo("Plain description");
        }

        @Test
        @DisplayName("HTML hoàn toàn trống meta → trả null (rỗng → null)")
        void emptyHtml() {
            String html = "<html><head></head><body>Just text</body></html>";
            var meta = fetcher.parseOgMetadata(html, "https://example.com");
            assertThat(meta).isNull();
        }

        @Test
        @DisplayName("Title quá dài bị cắt 300 ký tự")
        void titleCap() {
            String longTitle = "X".repeat(500);
            String html = "<html><head><title>" + longTitle + "</title></head></html>";
            var meta = fetcher.parseOgMetadata(html, "https://example.com");
            assertThat(meta).isNotNull();
            assertThat(meta.title()).hasSize(300);
        }
    }

    @Nested
    @DisplayName("isSafePublicHost — SSRF guard")
    class SsrfGuard {

        @Test
        @DisplayName("Loopback 127.0.0.1 / localhost → blocked")
        void loopbackBlocked() {
            assertThat(LinkPreviewFetcher.isSafePublicHost(URI.create("http://127.0.0.1"))).isFalse();
            assertThat(LinkPreviewFetcher.isSafePublicHost(URI.create("http://localhost"))).isFalse();
        }

        @Test
        @DisplayName("Private IP 10.x / 192.168.x / 172.16.x → blocked")
        void privateBlocked() {
            assertThat(LinkPreviewFetcher.isSafePublicHost(URI.create("http://10.0.0.1"))).isFalse();
            assertThat(LinkPreviewFetcher.isSafePublicHost(URI.create("http://192.168.1.1"))).isFalse();
            assertThat(LinkPreviewFetcher.isSafePublicHost(URI.create("http://172.16.0.1"))).isFalse();
        }

        @Test
        @DisplayName("Link-local 169.254.x → blocked (chống cloud metadata SSRF)")
        void linkLocalBlocked() {
            assertThat(LinkPreviewFetcher.isSafePublicHost(URI.create("http://169.254.169.254"))).isFalse();
        }
    }

    @Nested
    @DisplayName("fetch — scheme + URL guard")
    class FetchGuard {

        @Test
        @DisplayName("URL null / rỗng → null")
        void nullUrl() {
            assertThat(fetcher.fetch(null)).isNull();
            assertThat(fetcher.fetch("")).isNull();
            assertThat(fetcher.fetch("   ")).isNull();
        }

        @Test
        @DisplayName("URL không có scheme → null")
        void noScheme() {
            assertThat(fetcher.fetch("example.com")).isNull();
        }

        @Test
        @DisplayName("URL scheme khác http(s) → null")
        void badScheme() {
            assertThat(fetcher.fetch("ftp://example.com")).isNull();
            assertThat(fetcher.fetch("file:///etc/passwd")).isNull();
        }

        @Test
        @DisplayName("URL trỏ localhost → null (SSRF guard)")
        void localhostBlocked() {
            assertThat(fetcher.fetch("http://localhost:8080/test")).isNull();
            assertThat(fetcher.fetch("http://127.0.0.1/test")).isNull();
        }
    }

    @Nested
    @DisplayName("fetch with custom HttpClient")
    class CustomClientFetch {

        @Test
        @DisplayName("Body exceeding MAX_BODY_BYTES is truncated safely without OOM")
        void bodyTruncated() throws Exception {
            HttpClient mockHttp = mock(HttpClient.class);
            HttpResponse<InputStream> mockResponse = mock(HttpResponse.class);

            // Create a large input stream of 1.5MB
            byte[] largeData = new byte[1500000];
            String prefix = "<html><head><title>Test Title</title></head><body>";
            byte[] prefixBytes = prefix.getBytes(StandardCharsets.UTF_8);
            System.arraycopy(prefixBytes, 0, largeData, 0, prefixBytes.length);

            InputStream is = new ByteArrayInputStream(largeData);

            when(mockResponse.statusCode()).thenReturn(200);
            HttpHeaders headers = HttpHeaders.of(
                    Map.of("Content-Type", List.of("text/html")),
                    (k, v) -> true
            );
            when(mockResponse.headers()).thenReturn(headers);
            when(mockResponse.body()).thenReturn(is);

            when(mockHttp.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                    .thenReturn(mockResponse);

            LinkPreviewFetcher customFetcher = new LinkPreviewFetcher(mockHttp);
            var meta = customFetcher.fetch("http://8.8.8.8");

            assertThat(meta).isNotNull();
            assertThat(meta.title()).isEqualTo("Test Title");

            // Verify the stream is closed early and not fully consumed:
            // Since we started with 1,500,000 bytes and only read MAX_BODY_BYTES (1,000,000 bytes),
            // exactly 500,000 bytes should remain unread in the ByteArrayInputStream.
            assertThat(is.available()).isEqualTo(500000);
        }
    }

    @Nested
    @DisplayName("SEC-03 — SSRF qua redirect: validate lại host mỗi hop")
    class RedirectSsrfGuard {

        @Test
        @DisplayName("Redirect 302 → host nội bộ (169.254.169.254) → blocked → null")
        void redirectToCloudMetadataBlocked() throws Exception {
            // given — server công khai trả 302 trỏ tới metadata endpoint nội bộ
            HttpClient mockHttp = mock(HttpClient.class);
            HttpResponse<InputStream> redirect =
                    redirectResponse("http://169.254.169.254/latest/meta-data/");
            when(mockHttp.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                    .thenReturn(redirect);

            // when — fetch một URL công khai hợp lệ
            var meta = new LinkPreviewFetcher(mockHttp).fetch("http://8.8.8.8/start");

            // then — target redirect bị SSRF guard chặn, không có metadata rò rỉ
            assertThat(meta).isNull();
        }

        @Test
        @DisplayName("Redirect 302 → localhost → blocked → null")
        void redirectToLoopbackBlocked() throws Exception {
            HttpClient mockHttp = mock(HttpClient.class);
            HttpResponse<InputStream> redirect = redirectResponse("http://127.0.0.1:8080/internal");
            when(mockHttp.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                    .thenReturn(redirect);

            var meta = new LinkPreviewFetcher(mockHttp).fetch("http://8.8.8.8/start");

            assertThat(meta).isNull();
        }

        @Test
        @DisplayName("Redirect 302 → host công khai khác → theo redirect, parse OK")
        void redirectToPublicHostFollowed() throws Exception {
            // given — hop 1 trả 302 sang host công khai khác, hop 2 trả HTML
            HttpClient mockHttp = mock(HttpClient.class);
            String html = "<html><head><title>Final Page</title></head></html>";
            HttpResponse<InputStream> redirect = redirectResponse("http://8.8.4.4/final");
            HttpResponse<InputStream> ok = htmlResponse(200, html, "http://8.8.4.4/final");
            when(mockHttp.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                    .thenReturn(redirect)
                    .thenReturn(ok);

            // when
            var meta = new LinkPreviewFetcher(mockHttp).fetch("http://8.8.8.8/start");

            // then — redirect tới host công khai vẫn được phép
            assertThat(meta).isNotNull();
            assertThat(meta.title()).isEqualTo("Final Page");
        }

        @Test
        @DisplayName("Redirect 302 → scheme lạ (file://) → blocked → null")
        void redirectToNonHttpSchemeBlocked() throws Exception {
            HttpClient mockHttp = mock(HttpClient.class);
            HttpResponse<InputStream> redirect = redirectResponse("file:///etc/passwd");
            when(mockHttp.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                    .thenReturn(redirect);

            var meta = new LinkPreviewFetcher(mockHttp).fetch("http://8.8.8.8/start");

            assertThat(meta).isNull();
        }

        @Test
        @DisplayName("Vòng redirect vượt MAX_REDIRECTS → dừng → null")
        void tooManyRedirectsBlocked() throws Exception {
            // given — luôn trả 302 tới host công khai → dựa vào hop limit để dừng
            HttpClient mockHttp = mock(HttpClient.class);
            HttpResponse<InputStream> redirect = redirectResponse("http://8.8.8.8/loop");
            when(mockHttp.send(any(HttpRequest.class), any(HttpResponse.BodyHandler.class)))
                    .thenReturn(redirect);

            var meta = new LinkPreviewFetcher(mockHttp).fetch("http://8.8.8.8/start");

            assertThat(meta).isNull();
        }

        private HttpResponse<InputStream> redirectResponse(String location) {
            return response(302, Map.of("Location", List.of(location)),
                    new ByteArrayInputStream(new byte[0]), null);
        }

        private HttpResponse<InputStream> htmlResponse(int status, String html, String uri) {
            return response(status, Map.of("Content-Type", List.of("text/html")),
                    new ByteArrayInputStream(html.getBytes(StandardCharsets.UTF_8)),
                    URI.create(uri));
        }

        @SuppressWarnings("unchecked")
        private HttpResponse<InputStream> response(
                int status, Map<String, List<String>> headers, InputStream body, URI uri) {
            HttpResponse<InputStream> res = mock(HttpResponse.class);
            when(res.statusCode()).thenReturn(status);
            when(res.headers()).thenReturn(HttpHeaders.of(headers, (k, v) -> true));
            when(res.body()).thenReturn(body);
            when(res.uri()).thenReturn(uri);
            return res;
        }
    }
}
