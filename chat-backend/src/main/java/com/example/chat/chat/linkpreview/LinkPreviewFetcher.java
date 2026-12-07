package com.example.chat.chat.linkpreview;

import org.jsoup.Jsoup;
import org.jsoup.nodes.Document;
import org.jsoup.nodes.Element;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.InetAddress;
import java.net.URI;
import java.net.UnknownHostException;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Locale;

/**
 * Feature 017 — Fetch HTML từ một URL, parse Open Graph meta tags, trả
 * {@link LinkPreviewDtos.LinkPreviewMetadata}. Trả {@code null} khi fetch
 * lỗi (timeout, status non-2xx, IP private, response không phải HTML, v.v.).
 *
 * <p>Bảo mật:
 * <ul>
 *   <li>Chỉ scheme {@code http/https} (đã được {@code UrlExtractor} ràng buộc
 *       tại write-time; áp lại cho cả target của mỗi redirect).</li>
 *   <li>SSRF: chặn host resolve về private IP (127/8, 10/8, 172.16/12,
 *       192.168/16, link-local, loopback, multicast). {@code isSafePublicHost}
 *       chạy lại cho <b>từng</b> hop redirect, không chỉ URL gốc.</li>
 *   <li>Redirect được xử lý <b>thủ công</b> ({@link HttpClient.Redirect#NEVER}),
 *       tối đa {@link #MAX_REDIRECTS} hop; auto-follow bị tắt để không bỏ qua
 *       SSRF guard trên {@code Location}.</li>
 *   <li>Connect timeout 3s, request timeout 5s, max response body 1MB.</li>
 *   <li>User-Agent rõ ràng (định danh bot).</li>
 * </ul>
 *
 * <p><b>Residual DNS-rebinding:</b> guard resolve DNS rồi {@code HttpClient}
 * resolve lại khi connect (TOCTOU). Ta validate <b>mọi</b> địa chỉ trả về ở mỗi
 * hop để thu hẹp cửa sổ; pin IP triệt để cần custom resolver (JDK 18+) hoặc phá
 * verify TLS của HTTPS nên không áp dụng ở đây.
 */
@Component
public class LinkPreviewFetcher {

    private static final Logger log = LoggerFactory.getLogger(LinkPreviewFetcher.class);

    static final Duration CONNECT_TIMEOUT = Duration.ofSeconds(3);
    static final Duration REQUEST_TIMEOUT = Duration.ofSeconds(5);
    static final long MAX_BODY_BYTES = 1_000_000L;
    static final int MAX_REDIRECTS = 3;
    static final String USER_AGENT =
            "Mozilla/5.0 (compatible; app-chat-link-preview/1.0; +https://app-chat)";

    private final HttpClient http;

    public LinkPreviewFetcher() {
        this.http = HttpClient.newBuilder()
                .followRedirects(HttpClient.Redirect.NEVER)
                .connectTimeout(CONNECT_TIMEOUT)
                .build();
    }

    LinkPreviewFetcher(HttpClient http) {
        this.http = http;
    }

    /**
     * Trả metadata, hoặc {@code null} nếu fetch lỗi / SSRF blocked / không
     * parse được.
     */
    public LinkPreviewDtos.LinkPreviewMetadata fetch(String url) {
        URI uri = parseUri(url);
        if (uri == null) return null;
        try {
            HttpResponse<InputStream> res = sendFollowingRedirectsSafely(uri);
            if (res == null) return null;
            try (InputStream is = res.body()) {
                if (res.statusCode() < 200 || res.statusCode() >= 300) return null;

                String contentType = res.headers().firstValue("Content-Type").orElse("");
                if (!contentType.toLowerCase(Locale.ROOT).contains("html")) return null;

                byte[] body = readCapped(is);
                String html = new String(body, StandardCharsets.UTF_8);
                String baseUri = res.uri() != null ? res.uri().toString() : uri.toString();
                return parseOgMetadata(html, baseUri);
            }
        } catch (java.net.http.HttpTimeoutException ex) {
            log.debug("Link preview timeout: {}", uri);
            return null;
        } catch (Exception ex) {
            log.debug("Link preview fetch failed for {}: {}", uri, ex.getMessage());
            return null;
        }
    }

    /**
     * Gửi request và tự đi theo redirect, validate SSRF guard cho <b>từng</b>
     * hop (kể cả target của {@code Location}). Trả response cuối (non-redirect),
     * hoặc {@code null} khi: host bị chặn, redirect trỏ scheme lạ, thiếu
     * {@code Location}, hoặc vượt {@link #MAX_REDIRECTS} hop.
     */
    private HttpResponse<InputStream> sendFollowingRedirectsSafely(URI initial)
            throws java.io.IOException, InterruptedException {
        URI current = initial;
        for (int hop = 0; hop <= MAX_REDIRECTS; hop++) {
            if (!isSafePublicHost(current)) {
                log.debug("Link preview blocked (private/loopback): {}", current.getHost());
                return null;
            }
            HttpRequest req = HttpRequest.newBuilder(current)
                    .timeout(REQUEST_TIMEOUT)
                    .header("User-Agent", USER_AGENT)
                    .header("Accept", "text/html,application/xhtml+xml")
                    .GET().build();
            HttpResponse<InputStream> res = http.send(req, HttpResponse.BodyHandlers.ofInputStream());

            if (!isRedirect(res.statusCode())) {
                return res;
            }

            // Redirect: đóng body hop hiện tại, resolve Location và validate lại.
            res.body().close();
            URI next = resolveRedirectTarget(current, res);
            if (next == null) return null;
            current = next;
        }
        log.debug("Link preview: quá {} redirect từ {}", MAX_REDIRECTS, initial);
        return null;
    }

    private static boolean isRedirect(int status) {
        return status >= 300 && status < 400;
    }

    /**
     * Resolve {@code Location} của response redirect thành URI tuyệt đối và ràng
     * buộc scheme http/https. Trả {@code null} nếu thiếu {@code Location} hoặc
     * scheme không hợp lệ (chặn redirect sang {@code file:}, {@code gopher:}…).
     */
    private static URI resolveRedirectTarget(URI current, HttpResponse<InputStream> res) {
        String location = res.headers().firstValue("Location").orElse(null);
        if (location == null || location.isBlank()) return null;
        URI next;
        try {
            next = current.resolve(location.trim());
        } catch (IllegalArgumentException ex) {
            return null;
        }
        String scheme = next.getScheme();
        if (scheme == null
                || (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme))) {
            return null;
        }
        return next;
    }

    /** Đọc tối đa {@link #MAX_BODY_BYTES} byte từ stream, tránh OOM. */
    private static byte[] readCapped(InputStream is) throws java.io.IOException {
        ByteArrayOutputStream baos = new ByteArrayOutputStream();
        byte[] buffer = new byte[4096];
        int totalRead = 0;
        int read;
        int maxToRead = (int) Math.min(buffer.length, MAX_BODY_BYTES - totalRead);
        while (maxToRead > 0 && (read = is.read(buffer, 0, maxToRead)) != -1) {
            baos.write(buffer, 0, read);
            totalRead += read;
            maxToRead = (int) Math.min(buffer.length, MAX_BODY_BYTES - totalRead);
        }
        return baos.toByteArray();
    }

    /** Parse Open Graph + fallback {@code <title>}. Public để test trực tiếp. */
    public LinkPreviewDtos.LinkPreviewMetadata parseOgMetadata(String html, String baseUri) {
        Document doc = Jsoup.parse(html, baseUri);
        String title = metaContent(doc, "og:title");
        if (title == null || title.isBlank()) {
            Element t = doc.selectFirst("head > title");
            if (t != null) title = trimToNull(t.text());
        }
        String description = metaContent(doc, "og:description");
        if (description == null) description = metaContentName(doc, "description");
        String image = metaContent(doc, "og:image");
        String siteName = metaContent(doc, "og:site_name");

        title = capLen(title, 300);
        description = capLen(description, 600);
        image = capLen(image, 1000);
        siteName = capLen(siteName, 120);

        var meta = new LinkPreviewDtos.LinkPreviewMetadata(title, description, image, siteName);
        return meta.isEmpty() ? null : meta;
    }

    private static String metaContent(Document doc, String property) {
        Element e = doc.selectFirst("meta[property=" + property + "]");
        return e == null ? null : trimToNull(e.attr("content"));
    }

    private static String metaContentName(Document doc, String name) {
        Element e = doc.selectFirst("meta[name=" + name + "]");
        return e == null ? null : trimToNull(e.attr("content"));
    }

    private static String trimToNull(String s) {
        if (s == null) return null;
        String t = s.trim();
        return t.isEmpty() ? null : t;
    }

    private static String capLen(String s, int max) {
        if (s == null) return null;
        return s.length() <= max ? s : s.substring(0, max);
    }

    private static URI parseUri(String url) {
        if (url == null || url.isBlank()) return null;
        try {
            URI u = URI.create(url.trim());
            String scheme = u.getScheme();
            if (scheme == null) return null;
            if (!"http".equalsIgnoreCase(scheme) && !"https".equalsIgnoreCase(scheme)) return null;
            if (u.getHost() == null || u.getHost().isBlank()) return null;
            return u;
        } catch (IllegalArgumentException ex) {
            return null;
        }
    }

    /**
     * True khi host resolve về public IP. Chặn loopback / private / link-local
     * / multicast / any-local để chống SSRF.
     */
    static boolean isSafePublicHost(URI uri) {
        try {
            InetAddress[] addrs = InetAddress.getAllByName(uri.getHost());
            if (addrs.length == 0) return false;
            for (InetAddress a : addrs) {
                if (a.isLoopbackAddress() || a.isAnyLocalAddress()
                        || a.isLinkLocalAddress() || a.isSiteLocalAddress()
                        || a.isMulticastAddress()) {
                    return false;
                }
            }
            return true;
        } catch (UnknownHostException ex) {
            return false;
        }
    }
}
