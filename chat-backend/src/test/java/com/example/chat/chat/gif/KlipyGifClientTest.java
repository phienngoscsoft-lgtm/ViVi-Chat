package com.example.chat.chat.gif;

import com.example.chat.common.ApiException;
import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Đọc phản hồi của KLIPY. Phản hồi thật lồng nhiều cấp và có thể chứa phần tử
 * rác (quảng cáo, item thiếu file) nên các test ở đây bám sát hình dạng JSON
 * trong tài liệu KLIPY hơn là JSON lý tưởng.
 */
@DisplayName("KlipyGifClient — đọc phản hồi kho GIF KLIPY")
class KlipyGifClientTest {

    private static final AppProperties.Gif CONFIG =
            new AppProperties.Gif("test-key", "https://api.klipy.test", "vi_VN", "medium", 1_000_000);

    @Nested
    @DisplayName("Danh sách GIF (trending / search)")
    class ListGifs {

        @Test
        @DisplayName("Phản hồi hợp lệ → trả đúng slug, ảnh xem trước bản nhẹ và cờ còn trang sau")
        void fetchTrending_validResponse_mapsItemsAndPaging() {
            // given — mỗi GIF có 2 biến thể; bản xem trước phải lấy "sm" (nhẹ) chứ không phải "hd"
            var stubHttp = new StubHttpClient("""
                {
                  "result": true,
                  "data": {
                    "data": [
                      {
                        "slug": "hello-hi-662",
                        "title": "Hello",
                        "file": {
                          "hd": { "gif": { "url": "https://static.klipy.test/hd.gif", "width": 498, "height": 498, "size": 4001918 } },
                          "sm": { "gif": { "url": "https://static.klipy.test/sm.gif", "width": 220, "height": 220, "size": 314884 } }
                        }
                      }
                    ],
                    "current_page": 2,
                    "has_next": true
                  }
                }
                """);
            var client = new KlipyGifClient(CONFIG, stubHttp);

            // when
            var page = client.fetchTrending(2, 24, "user_1");

            // then
            assertThat(page.items()).hasSize(1);
            var item = page.items().get(0);
            assertThat(item.slug()).isEqualTo("hello-hi-662");
            assertThat(item.title()).isEqualTo("Hello");
            assertThat(item.previewUrl())
                    .as("ảnh lưới phải là bản nhẹ để cuộn mượt")
                    .isEqualTo("https://static.klipy.test/sm.gif");
            assertThat(item.previewWidth()).isEqualTo(220);
            assertThat(page.page()).isEqualTo(2);
            assertThat(page.hasNext()).isTrue();
        }

        @Test
        @DisplayName("Phần tử thiếu slug hoặc thiếu file ảnh → bị bỏ qua, không làm hỏng cả trang")
        void fetchTrending_itemsWithoutUsableMedia_areSkipped() {
            var stubHttp = new StubHttpClient("""
                {
                  "result": true,
                  "data": {
                    "data": [
                      { "title": "Quảng cáo chèn giữa", "file": { "sm": { "gif": { "url": "https://static.klipy.test/ad.gif" } } } },
                      { "slug": "khong-co-file", "title": "Hỏng", "file": {} },
                      { "slug": "hop-le", "title": "OK", "file": { "sm": { "gif": { "url": "https://static.klipy.test/ok.gif", "width": 220, "height": 165 } } } }
                    ],
                    "current_page": 1,
                    "has_next": false
                  }
                }
                """);
            var client = new KlipyGifClient(CONFIG, stubHttp);

            var page = client.fetchTrending(1, 24, "user_1");

            assertThat(page.items())
                    .as("chỉ giữ phần tử vừa có slug vừa có ảnh")
                    .extracting(GifDtos.GifItem::slug)
                    .containsExactly("hop-le");
        }

        @Test
        @DisplayName("KLIPY báo lỗi bằng result:false (key sai, hết quota) → 503 dù HTTP vẫn 200")
        void fetchTrending_resultFalse_throwsServiceUnavailable() {
            // given — KLIPY trả HTTP 200 kèm cờ lỗi trong thân phản hồi
            var stubHttp = new StubHttpClient("""
                {"result":false,"errors":{"message":["The provided API key is invalid: [test]"]}}
                """);
            var client = new KlipyGifClient(CONFIG, stubHttp);

            assertThatThrownBy(() -> client.fetchTrending(1, 24, "user_1"))
                    .isInstanceOf(ApiException.class)
                    .satisfies(ex -> assertThat(((ApiException) ex).getCode())
                            .isEqualTo("GIF_SERVICE_UNAVAILABLE"));
        }

        @Test
        @DisplayName("Từ khoá tìm kiếm có dấu và khoảng trắng → được encode vào URL")
        void search_queryWithSpaces_isUrlEncoded() {
            var stubHttp = new StubHttpClient("""
                {"result":true,"data":{"data":[],"current_page":1,"has_next":false}}
                """);
            var client = new KlipyGifClient(CONFIG, stubHttp);

            client.search("chào buổi sáng", 1, 24, "user_1");

            assertThat(stubHttp.lastUri())
                    .contains("/api/v1/test-key/gifs/search")
                    .contains("q=ch%C3%A0o+bu%E1%BB%95i+s%C3%A1ng");
        }
    }

    @Nested
    @DisplayName("Chọn bản để gửi")
    class PickSendable {

        @Test
        @DisplayName("Bản nét nhất còn dưới trần dung lượng được chọn")
        void findSendable_picksLargestVariantWithinLimit() {
            // given — "md" 3.7MB vượt trần 1MB, "sm" 314KB thì vừa
            var client = new KlipyGifClient(CONFIG, new StubHttpClient(itemsResponse()));

            var sendable = client.findSendable("hello-hi-662", 1_000_000);

            assertThat(sendable).isPresent();
            assertThat(sendable.get().url()).isEqualTo("https://static.klipy.test/sm.gif");
            assertThat(sendable.get().sizeBytes()).isEqualTo(314_884);
        }

        @Test
        @DisplayName("Mọi bản đều vượt trần → vẫn trả bản nhỏ nhất để thử tải")
        void findSendable_allVariantsTooLarge_fallsBackToSmallest() {
            var client = new KlipyGifClient(CONFIG, new StubHttpClient(itemsResponse()));

            var sendable = client.findSendable("hello-hi-662", 1_000);

            assertThat(sendable).isPresent();
            assertThat(sendable.get().sizeBytes()).isEqualTo(314_884);
        }

        @Test
        @DisplayName("Slug không còn tồn tại (mảng rỗng) → empty, không ném lỗi")
        void findSendable_unknownSlug_returnsEmpty() {
            var stubHttp = new StubHttpClient("""
                {"result":true,"data":[]}
                """);
            var client = new KlipyGifClient(CONFIG, stubHttp);

            assertThat(client.findSendable("da-bi-go", 1_000_000)).isEmpty();
        }

        private String itemsResponse() {
            return """
                {
                  "result": true,
                  "data": [
                    {
                      "slug": "hello-hi-662",
                      "title": "Hello",
                      "file": {
                        "hd": { "gif": { "url": "https://static.klipy.test/hd.gif", "width": 498, "height": 498, "size": 4001918 } },
                        "md": { "gif": { "url": "https://static.klipy.test/md.gif", "width": 498, "height": 498, "size": 3721260 } },
                        "sm": { "gif": { "url": "https://static.klipy.test/sm.gif", "width": 220, "height": 220, "size": 314884 } }
                      }
                    }
                  ]
                }
                """;
        }
    }

    @Nested
    @DisplayName("Cấu hình")
    class Configuration {

        @Test
        @DisplayName("Thiếu API key → isConfigured() false để tắt tính năng thay vì lỗi lúc gọi")
        void isConfigured_missingApiKey_returnsFalse() {
            var noKey = new AppProperties.Gif("  ", null, null, null, 0);
            var client = new KlipyGifClient(noKey, new StubHttpClient("{}"));

            assertThat(client.isConfigured()).isFalse();
        }
    }

    /**
     * HttpClient giả trả sẵn một thân phản hồi và ghi lại URI đã gọi. Dùng lớp
     * tự viết thay vì mock để test đọc được rõ ràng — HttpClient có nhiều
     * overload khiến mock rối.
     */
    private static class StubHttpClient extends HttpClient {

        private final String body;
        private final List<String> requestedUris = new ArrayList<>();

        StubHttpClient(String body) {
            this.body = body;
        }

        String lastUri() {
            return requestedUris.get(requestedUris.size() - 1);
        }

        @Override
        @SuppressWarnings("unchecked")
        public <T> HttpResponse<T> send(HttpRequest request, HttpResponse.BodyHandler<T> handler) {
            requestedUris.add(request.uri().toString());
            return (HttpResponse<T>) new StubResponse(request, body);
        }

        @Override
        public <T> java.util.concurrent.CompletableFuture<HttpResponse<T>> sendAsync(
                HttpRequest request, HttpResponse.BodyHandler<T> handler) {
            return java.util.concurrent.CompletableFuture.completedFuture(send(request, handler));
        }

        @Override
        public <T> java.util.concurrent.CompletableFuture<HttpResponse<T>> sendAsync(
                HttpRequest request, HttpResponse.BodyHandler<T> handler,
                HttpResponse.PushPromiseHandler<T> pushHandler) {
            return sendAsync(request, handler);
        }

        @Override public java.util.Optional<java.net.CookieHandler> cookieHandler() { return java.util.Optional.empty(); }
        @Override public java.util.Optional<java.time.Duration> connectTimeout() { return java.util.Optional.empty(); }
        @Override public Redirect followRedirects() { return Redirect.NEVER; }
        @Override public java.util.Optional<java.net.ProxySelector> proxy() { return java.util.Optional.empty(); }
        @Override public javax.net.ssl.SSLContext sslContext() { throw new UnsupportedOperationException(); }
        @Override public javax.net.ssl.SSLParameters sslParameters() { throw new UnsupportedOperationException(); }
        @Override public java.util.Optional<java.net.Authenticator> authenticator() { return java.util.Optional.empty(); }
        @Override public Version version() { return Version.HTTP_1_1; }
        @Override public java.util.Optional<java.util.concurrent.Executor> executor() { return java.util.Optional.empty(); }
    }

    private record StubResponse(HttpRequest request, Object payload) implements HttpResponse<Object> {
        @Override public int statusCode() { return 200; }
        @Override public HttpRequest request() { return request; }
        @Override public java.util.Optional<HttpResponse<Object>> previousResponse() { return java.util.Optional.empty(); }
        @Override public java.net.http.HttpHeaders headers() {
            return java.net.http.HttpHeaders.of(java.util.Map.of(), (a, b) -> true);
        }
        @Override public Object body() { return payload; }
        @Override public java.util.Optional<javax.net.ssl.SSLSession> sslSession() { return java.util.Optional.empty(); }
        @Override public java.net.URI uri() { return request.uri(); }
        @Override public HttpClient.Version version() { return HttpClient.Version.HTTP_1_1; }
    }
}
