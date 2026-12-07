package com.example.chat.chat.gif;

import com.example.chat.common.ApiException;
import com.example.chat.config.AppProperties;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.InetAddress;
import java.net.URI;
import java.net.URLEncoder;
import java.net.UnknownHostException;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;

/**
 * Biên nói chuyện với KLIPY (kho GIF thay thế Tenor sau khi Google đóng API
 * Tenor ngày 30/06/2026).
 *
 * <p>API key nằm trong <b>đường dẫn</b> URL chứ không phải header — đó là quy
 * ước của KLIPY, nên key tuyệt đối không được lộ ra client; mọi lời gọi đều đi
 * qua backend.
 *
 * <p>Chỉ tải file từ URL do chính KLIPY trả về, và vẫn kiểm tra host resolve ra
 * IP public trước khi tải (cùng lý do chống SSRF như
 * {@code LinkPreviewFetcher}) — phòng trường hợp phản hồi API bị chỉnh sửa.
 */
@Component
public class KlipyGifClient {

    private static final Logger log = LoggerFactory.getLogger(KlipyGifClient.class);

    private static final Duration CONNECT_TIMEOUT = Duration.ofSeconds(3);
    private static final Duration REQUEST_TIMEOUT = Duration.ofSeconds(5);

    /**
     * Client bỏ cuộc sau 15s (ApiClient), nên cả chuỗi tra slug → tải file →
     * đẩy lên storage phải gọn hơn ngần ấy. Tải lâu hơn 8s thì báo lỗi để người
     * dùng bấm lại còn hơn giữ luồng cho một kết quả không ai còn chờ.
     */
    private static final Duration DOWNLOAD_TIMEOUT = Duration.ofSeconds(8);

    /** CDN thường trả file trực tiếp; vài hop là đủ cho trường hợp đổi domain. */
    private static final int MAX_DOWNLOAD_REDIRECTS = 3;

    /** Thứ tự ưu tiên biến thể khi chọn ảnh xem trước cho lưới: nhẹ trước. */
    private static final List<String> PREVIEW_VARIANTS = List.of("sm", "xs", "md", "hd");

    /**
     * Thứ tự ưu tiên khi chọn bản để gửi thật.
     *
     * <p>"sm" (~220px, vài trăm KB) đứng trước "md"/"hd" (cùng độ phân giải
     * nhưng nặng vài MB): trong khung chat bong bóng ảnh chỉ rộng vài trăm
     * pixel nên bản nặng không đẹp hơn, chỉ tốn dung lượng lưu trữ và data của
     * người nhận.
     */
    private static final List<String> SEND_VARIANTS = List.of("sm", "md", "xs", "hd");

    private final AppProperties.Gif cfg;
    private final HttpClient http;
    private final ObjectMapper mapper = new ObjectMapper();

    @org.springframework.beans.factory.annotation.Autowired
    public KlipyGifClient(AppProperties props) {
        // Redirect tắt và xử lý thủ công: auto-follow sẽ bỏ qua kiểm tra host ở
        // mỗi hop, tức là một `Location` trỏ về IP nội bộ đi lọt (SSRF).
        this(props.gif(), HttpClient.newBuilder()
                .followRedirects(HttpClient.Redirect.NEVER)
                .connectTimeout(CONNECT_TIMEOUT)
                .build());
    }

    KlipyGifClient(AppProperties.Gif cfg, HttpClient http) {
        this.cfg = cfg;
        this.http = http;
    }

    /** True khi đã cấu hình API key — chưa có thì tab GIF tắt thay vì lỗi 500. */
    public boolean isConfigured() {
        return cfg != null && cfg.apiKey() != null && !cfg.apiKey().isBlank();
    }

    public GifDtos.GifPage fetchTrending(int page, int perPage, String customerId) {
        return fetchPage("gifs/trending?" + pagingParams(page, perPage, customerId));
    }

    public GifDtos.GifPage search(String query, int page, int perPage, String customerId) {
        return fetchPage("gifs/search?q=" + encode(query)
                + "&" + pagingParams(page, perPage, customerId));
    }

    /**
     * Tra một GIF theo slug để lấy URL file thật lúc gửi. Trả empty khi KLIPY
     * không còn GIF đó (đã gỡ, slug sai).
     */
    public Optional<SendableGif> findSendable(String slug, long maxBytes) {
        JsonNode root = getJson("gifs/items?slugs=" + encode(slug));
        JsonNode items = root.path("data");
        // items API trả mảng phẳng ở `data`, các endpoint phân trang lồng thêm
        // một cấp `data.data` — chấp nhận cả hai để không phụ thuộc chi tiết đó.
        if (items.isObject()) {
            items = items.path("data");
        }
        if (!items.isArray() || items.isEmpty()) {
            return Optional.empty();
        }
        return pickSendable(items.get(0), maxBytes);
    }

    /**
     * Báo cho KLIPY biết GIF đã được chia sẻ. Đây là tín hiệu xếp hạng của họ và
     * là điều kiện dùng API — nhưng không phải việc người dùng chờ đợi, nên lỗi
     * ở đây chỉ ghi log, không làm hỏng lượt gửi.
     */
    public void notifyShared(String slug, String customerId) {
        try {
            HttpRequest req = HttpRequest.newBuilder(URI.create(endpoint("gifs/share/" + encode(slug))))
                    .timeout(REQUEST_TIMEOUT)
                    .header("Content-Type", "application/json")
                    .POST(HttpRequest.BodyPublishers.ofString(
                            "{\"customer_id\":\"" + escapeJson(customerId) + "\"}"))
                    .build();
            http.send(req, HttpResponse.BodyHandlers.discarding());
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        } catch (Exception ex) {
            log.debug("Không báo được lượt chia sẻ GIF {} cho KLIPY: {}", slug, ex.getMessage());
        }
    }

    /**
     * Tải nội dung GIF về. {@code maxBytes} là trần cứng: quá cỡ thì dừng đọc và
     * báo lỗi thay vì nuốt hết vào bộ nhớ.
     */
    public byte[] download(String fileUrl, long maxBytes) {
        URI current = URI.create(fileUrl);
        try {
            for (int hop = 0; hop <= MAX_DOWNLOAD_REDIRECTS; hop++) {
                if (!isSafePublicHost(current)) {
                    log.warn("Chặn tải GIF từ host không hợp lệ: {}", current.getHost());
                    throw ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF");
                }
                HttpRequest req = HttpRequest.newBuilder(current)
                        .timeout(DOWNLOAD_TIMEOUT)
                        .header("Accept", "image/gif,image/*")
                        .GET().build();
                HttpResponse<InputStream> res =
                        http.send(req, HttpResponse.BodyHandlers.ofInputStream());

                if (res.statusCode() >= 300 && res.statusCode() < 400) {
                    res.body().close();
                    current = resolveRedirect(current, res);
                    continue;
                }
                try (InputStream body = res.body()) {
                    if (res.statusCode() < 200 || res.statusCode() >= 300) {
                        throw ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF");
                    }
                    return readCapped(body, maxBytes);
                }
            }
            log.warn("Tải GIF vượt quá {} lần chuyển hướng", MAX_DOWNLOAD_REDIRECTS);
            throw ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF");
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw unavailable();
        } catch (ApiException ex) {
            throw ex;
        } catch (Exception ex) {
            log.warn("Tải GIF thất bại từ {}: {}", current.getHost(), ex.getMessage());
            throw unavailable();
        }
    }

    /**
     * Địa chỉ của hop tiếp theo. Ràng buộc scheme http/https để redirect không
     * lái sang {@code file:} hay giao thức lạ; host được kiểm lại ở đầu vòng lặp.
     */
    private static URI resolveRedirect(URI current, HttpResponse<InputStream> res) {
        String location = res.headers().firstValue("Location").orElse(null);
        if (location == null || location.isBlank()) {
            throw ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF");
        }
        URI next;
        try {
            next = current.resolve(location.trim());
        } catch (IllegalArgumentException ex) {
            throw ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF");
        }
        String scheme = next.getScheme();
        if (scheme == null
                || (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme))) {
            throw ApiException.badRequest("GIF_UNAVAILABLE", "Không tải được ảnh GIF");
        }
        return next;
    }

    private GifDtos.GifPage fetchPage(String path) {
        JsonNode root = getJson(path);
        JsonNode data = root.path("data");
        JsonNode items = data.path("data");
        List<GifDtos.GifItem> result = new ArrayList<>();
        if (items.isArray()) {
            for (JsonNode item : items) {
                toGifItem(item).ifPresent(result::add);
            }
        }
        return new GifDtos.GifPage(
                result,
                data.path("current_page").asInt(1),
                data.path("has_next").asBoolean(false));
    }

    /**
     * Đổi một phần tử của KLIPY thành {@link GifDtos.GifItem}. Bỏ qua phần tử
     * thiếu slug hoặc không có biến thể ảnh nào dùng được — phản hồi còn chèn cả
     * quảng cáo và item lạ nên không giả định mọi phần tử đều hợp lệ.
     */
    private Optional<GifDtos.GifItem> toGifItem(JsonNode item) {
        String slug = item.path("slug").asText(null);
        if (slug == null || slug.isBlank()) {
            return Optional.empty();
        }
        for (String variant : PREVIEW_VARIANTS) {
            JsonNode gif = item.path("file").path(variant).path("gif");
            String url = gif.path("url").asText(null);
            if (url != null && !url.isBlank()) {
                return Optional.of(new GifDtos.GifItem(
                        slug,
                        item.path("title").asText(""),
                        url,
                        gif.path("width").asInt(0),
                        gif.path("height").asInt(0)));
            }
        }
        return Optional.empty();
    }

    /**
     * Chọn biến thể để gửi: bản đầu tiên theo {@link #SEND_VARIANTS} còn nằm
     * trong {@code maxBytes}. Nhìn size thật chứ không tin tên biến thể — KLIPY
     * đôi khi trả bản "md" gần bằng "hd".
     */
    private Optional<SendableGif> pickSendable(JsonNode item, long maxBytes) {
        SendableGif smallest = null;
        for (String variant : SEND_VARIANTS) {
            JsonNode gif = item.path("file").path(variant).path("gif");
            String url = gif.path("url").asText(null);
            if (url == null || url.isBlank()) {
                continue;
            }
            long size = gif.path("size").asLong(0);
            var candidate = new SendableGif(url, size,
                    gif.path("width").asInt(0), gif.path("height").asInt(0));
            if (size > 0 && size <= maxBytes) {
                return Optional.of(candidate);
            }
            if (smallest == null || (size > 0 && size < smallest.sizeBytes())) {
                smallest = candidate;
            }
        }
        // Mọi biến thể đều vượt trần → vẫn trả bản nhỏ nhất; `download` sẽ chặn
        // nếu nội dung thật cũng quá cỡ.
        return Optional.ofNullable(smallest);
    }

    private JsonNode getJson(String path) {
        HttpRequest req = HttpRequest.newBuilder(URI.create(endpoint(path)))
                .timeout(REQUEST_TIMEOUT)
                .header("Accept", "application/json")
                .GET().build();
        final HttpResponse<String> res;
        try {
            res = http.send(req, HttpResponse.BodyHandlers.ofString());
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw unavailable();
        } catch (Exception ex) {
            log.warn("Gọi KLIPY thất bại ({}): {}", path, ex.getMessage());
            throw unavailable();
        }
        if (res.statusCode() < 200 || res.statusCode() >= 300) {
            log.warn("KLIPY trả HTTP {} cho {}", res.statusCode(), path);
            throw unavailable();
        }
        return parseBody(res.body(), path);
    }

    /**
     * KLIPY trả HTTP 200 kể cả khi hỏng (key sai, hết quota) và báo lỗi bằng cờ
     * {@code result:false} trong thân phản hồi — nên phải xét cờ này, không chỉ
     * status code.
     */
    JsonNode parseBody(String body, String path) {
        final JsonNode root;
        try {
            root = mapper.readTree(body);
        } catch (Exception ex) {
            log.warn("KLIPY trả JSON không đọc được cho {}: {}", path, ex.getMessage());
            throw unavailable();
        }
        if (!root.path("result").asBoolean(false)) {
            log.warn("KLIPY từ chối {}: {}", path, root.path("errors").toString());
            throw unavailable();
        }
        return root;
    }

    private String endpoint(String path) {
        return cfg.baseUrl() + "/api/v1/" + cfg.apiKey() + "/" + path;
    }

    private String pagingParams(int page, int perPage, String customerId) {
        return "page=" + page
                + "&per_page=" + perPage
                + "&customer_id=" + encode(customerId)
                + "&locale=" + encode(cfg.locale())
                + "&content_filter=" + encode(cfg.contentFilter());
    }

    private static ApiException unavailable() {
        return new ApiException(org.springframework.http.HttpStatus.SERVICE_UNAVAILABLE,
                "GIF_SERVICE_UNAVAILABLE", "Kho GIF đang không phản hồi, thử lại sau");
    }

    private static String encode(String raw) {
        return URLEncoder.encode(raw == null ? "" : raw, StandardCharsets.UTF_8);
    }

    private static String escapeJson(String raw) {
        return raw == null ? "" : raw.replace("\\", "\\\\").replace("\"", "\\\"");
    }

    /** Đọc tối đa {@code maxBytes}; vượt trần là lỗi chứ không cắt cụt file. */
    private static byte[] readCapped(InputStream is, long maxBytes) throws java.io.IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buffer = new byte[8192];
        long total = 0;
        int read;
        while ((read = is.read(buffer)) != -1) {
            total += read;
            if (total > maxBytes) {
                throw ApiException.badRequest("GIF_TOO_LARGE", "Ảnh GIF quá lớn");
            }
            out.write(buffer, 0, read);
        }
        return out.toByteArray();
    }

    /** Chặn host resolve về IP nội bộ (loopback, private, link-local, multicast). */
    private static boolean isSafePublicHost(URI uri) {
        if (uri.getHost() == null || uri.getHost().isBlank()) {
            return false;
        }
        String scheme = uri.getScheme();
        if (scheme == null || (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme))) {
            return false;
        }
        try {
            InetAddress[] addresses = InetAddress.getAllByName(uri.getHost());
            if (addresses.length == 0) {
                return false;
            }
            for (InetAddress address : addresses) {
                if (address.isLoopbackAddress() || address.isAnyLocalAddress()
                        || address.isLinkLocalAddress() || address.isSiteLocalAddress()
                        || address.isMulticastAddress()) {
                    return false;
                }
            }
            return true;
        } catch (UnknownHostException ex) {
            return false;
        }
    }

    /** Bản GIF cụ thể đã chọn để tải về và gửi đi. */
    public record SendableGif(String url, long sizeBytes, int width, int height) {}
}
