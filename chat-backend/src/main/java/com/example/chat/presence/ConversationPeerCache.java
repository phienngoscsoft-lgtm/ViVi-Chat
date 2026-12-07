package com.example.chat.presence;

import com.example.chat.chat.conversation.ConversationMemberRepository;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;

/**
 * Feature 036 — Nhớ tạm tập người có ít nhất một hội thoại chung với người hỏi.
 *
 * <p>Vì sao cần nhớ tạm: mỗi máy khách hỏi trạng thái 20 giây một lần. Không có
 * lớp này thì 200 người online tạo ra ~10 truy vấn/giây thường trực vào Postgres
 * chỉ để kiểm quyền — trả giá cho một thứ gần như không đổi.
 *
 * <p>Hệ quả duy nhất của bản nhớ cũ: người vừa được thêm vào hội thoại phải chờ
 * tối đa một hạn nhớ tạm mới thấy trạng thái của nhau. Chậm một nhịp, không phải
 * lỗ hổng.
 */
@Component
public class ConversationPeerCache {

    private final ConversationMemberRepository memberRepository;
    private final Duration ttl;
    private final Map<String, CachedPeers> cacheByUserId = new ConcurrentHashMap<>();

    public ConversationPeerCache(ConversationMemberRepository memberRepository, PresenceProperties props) {
        this.memberRepository = memberRepository;
        this.ttl = Duration.ofSeconds(props.peerCacheTtlSeconds());
    }

    public Set<String> peersOf(String userId) {
        CachedPeers cached = cacheByUserId.get(userId);
        Instant now = Instant.now();
        if (cached != null && cached.isFreshAt(now, ttl)) {
            return cached.peerUserIds();
        }
        Set<String> peerUserIds = Set.copyOf(memberRepository.findPeerUserIds(userId));
        cacheByUserId.put(userId, new CachedPeers(peerUserIds, now));
        evictStale(now);
        return peerUserIds;
    }

    /**
     * Dọn ngay trong đường đọc thay vì bằng một tác vụ nền riêng: bảng chỉ lớn
     * bằng số người đang hoạt động, và mỗi lần nạp lại là một dịp dọn miễn phí.
     */
    private void evictStale(Instant now) {
        cacheByUserId.entrySet().removeIf(entry -> !entry.getValue().isFreshAt(now, ttl));
    }

    private record CachedPeers(Set<String> peerUserIds, Instant loadedAt) {
        boolean isFreshAt(Instant now, Duration ttl) {
            return loadedAt.plus(ttl).isAfter(now);
        }
    }
}
