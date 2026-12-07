package com.example.chat.presence;

import com.example.chat.presence.PresenceDtos.PresenceListResponse;
import com.example.chat.presence.PresenceDtos.UserPresenceDto;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;

/**
 * Feature 036 — Suy trạng thái hoạt động từ sổ ghi, sau khi đã lọc theo quan hệ
 * hội thoại. Không biết gì về HTTP.
 */
@Service
public class PresenceService {

    private final UserPresenceRegistry registry;
    private final ConversationPeerCache peerCache;
    private final Duration onlineWindow;

    public PresenceService(UserPresenceRegistry registry,
                           ConversationPeerCache peerCache,
                           PresenceProperties props) {
        this.registry = registry;
        this.peerCache = peerCache;
        this.onlineWindow = Duration.ofSeconds(props.onlineWindowSeconds());
    }

    public PresenceListResponse presenceFor(String viewerId, List<String> requestedUserIds) {
        Instant now = Instant.now();
        Set<String> uniqueUserIds = new LinkedHashSet<>(requestedUserIds);
        Set<String> visibleUserIds = peerCache.peersOf(viewerId);

        List<UserPresenceDto> items = new ArrayList<>(uniqueUserIds.size());
        for (String userId : uniqueUserIds) {
            items.add(visibleUserIds.contains(userId)
                    ? presenceOf(userId, now)
                    : UserPresenceDto.unknown(userId));
        }
        return new PresenceListResponse(items, now);
    }

    private UserPresenceDto presenceOf(String userId, Instant now) {
        Instant lastActiveAt = registry.lastActiveAt(userId);
        if (lastActiveAt == null) {
            return UserPresenceDto.unknown(userId);
        }
        boolean online = !lastActiveAt.plus(onlineWindow).isBefore(now);
        return new UserPresenceDto(userId, online, lastActiveAt);
    }
}
