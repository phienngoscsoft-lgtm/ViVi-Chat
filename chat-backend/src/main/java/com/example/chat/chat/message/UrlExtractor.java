package com.example.chat.chat.message;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Feature 013 — Phát hiện URL trong text tin nhắn tại write-time.
 *
 * Regex `https?://[^\s)]+`: chỉ bắt scheme http/https (xem research.md R2).
 * KHÔNG hỗ trợ scheme-less (www.example.com) — quá nhiều false positive.
 * Cắt ở whitespace hoặc dấu ')' để xử lý đúng URL trong markdown link
 * dạng `[text](https://a.com)`.
 */
public final class UrlExtractor {

    private static final Pattern URL_PATTERN =
            Pattern.compile("https?://[^\\s)]+", Pattern.CASE_INSENSITIVE);

    private UrlExtractor() {}

    /** Trả URL đầu tiên trong text, hoặc null nếu không có (hoặc text null/blank). */
    public static String firstUrlIn(String text) {
        if (text == null || text.isBlank()) return null;
        Matcher m = URL_PATTERN.matcher(text);
        return m.find() ? m.group() : null;
    }

    public static boolean containsUrl(String text) {
        return firstUrlIn(text) != null;
    }

    /**
     * Rút domain (host) từ một URL. Trả null nếu URL không parse được. Dùng
     * cho LinkSection hiển thị "github.com" thay vì full URL ở dòng đầu.
     */
    public static String domainOf(String url) {
        if (url == null || url.isBlank()) return null;
        try {
            // Dùng java.net.URI thay vì URL để không kích hoạt DNS lookup.
            var uri = java.net.URI.create(url);
            var host = uri.getHost();
            if (host == null) return null;
            return host.startsWith("www.") ? host.substring(4) : host;
        } catch (IllegalArgumentException ex) {
            return null;
        }
    }
}
