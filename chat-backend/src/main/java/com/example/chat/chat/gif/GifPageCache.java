package com.example.chat.chat.gif;

import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.function.Supplier;

/**
 * Cache ngắn hạn cho danh sách GIF (thịnh hành + kết quả tìm kiếm).
 *
 * <p>Lý do tồn tại: mỗi lần một người mở tab GIF là một lượt gọi ra KLIPY, mà
 * key ở chế độ Testing chỉ cho <b>100 lượt/giờ</b> — mười người dùng bình thường
 * là cạn. Danh sách thịnh hành và kết quả tìm kiếm gần như không đổi trong vài
 * phút, nên dùng chung một bản là đủ tươi.
 *
 * <p>Cache dùng chung cho mọi người dùng: hai endpoint này không cá nhân hoá
 * (khác {@code gifs/recent} — thứ ta không dùng).
 *
 * <p>Bộ nhớ có trần cứng {@link #MAX_ENTRIES}: bản ghi cũ nhất bị đẩy ra khi
 * đầy, nên một người gõ tìm kiếm liên tục không thể làm phình heap.
 */
@Component
public class GifPageCache {

    static final Duration TTL = Duration.ofMinutes(5);

    /** Mỗi bản ghi là ~24 mục nhỏ (slug + URL); 200 bản ghi là vài trăm KB. */
    static final int MAX_ENTRIES = 200;

    private final Map<String, CacheEntry> entries = new LinkedHashMap<>(16, 0.75f, true) {
        @Override
        protected boolean removeEldestEntry(Map.Entry<String, CacheEntry> eldest) {
            return size() > MAX_ENTRIES;
        }
    };

    /**
     * Trả bản đã cache còn hạn, hoặc gọi {@code loader} rồi cache kết quả.
     *
     * <p>Không khoá quanh {@code loader}: hai người cùng mở tab lúc cache vừa
     * hết hạn thì gọi ra ngoài hai lần — chấp nhận được, đổi lại không ai bị
     * chặn sau một lời gọi mạng đang chậm.
     */
    public GifDtos.GifPage get(String key, Supplier<GifDtos.GifPage> loader) {
        Instant now = Instant.now();
        CacheEntry cached = read(key);
        if (cached != null && cached.expiresAt().isAfter(now)) {
            return cached.page();
        }
        GifDtos.GifPage fresh = loader.get();
        write(key, new CacheEntry(fresh, now.plus(TTL)));
        return fresh;
    }

    private synchronized CacheEntry read(String key) {
        return entries.get(key);
    }

    private synchronized void write(String key, CacheEntry entry) {
        entries.put(key, entry);
    }

    synchronized int size() {
        return entries.size();
    }

    synchronized void clear() {
        entries.clear();
    }

    private record CacheEntry(GifDtos.GifPage page, Instant expiresAt) {}
}
