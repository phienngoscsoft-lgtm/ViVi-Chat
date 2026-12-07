package com.example.chat.chat.typing;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.common.ApiException;
import com.example.chat.user.UserJpaRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;

/**
 * Feature 004 — Typing Indicator.
 *
 * Validate caller/peer, áp rate-limit, publish payload {@code TypingEventPayload}
 * lên kênh {@code typing:dm:{minId}_{maxId}}. Không lưu DB.
 */
@Service
public class TypingService {

    private static final Logger log = LoggerFactory.getLogger(TypingService.class);
    private static final String TYPING_CHANNEL_PREFIX = "typing:dm:";

    private final UserJpaRepository userRepository;
    private final CentrifugoClient centrifugoClient;
    private final TypingRateLimiter rateLimiter;
    private final RoomAccessGuard roomAccessGuard;
    private final ConversationMemberRepository memberRepository;

    public TypingService(UserJpaRepository userRepository,
                         CentrifugoClient centrifugoClient,
                         TypingRateLimiter rateLimiter,
                         RoomAccessGuard roomAccessGuard,
                         ConversationMemberRepository memberRepository) {
        this.userRepository = userRepository;
        this.centrifugoClient = centrifugoClient;
        this.rateLimiter = rateLimiter;
        this.roomAccessGuard = roomAccessGuard;
        this.memberRepository = memberRepository;
    }

    /**
     * Phát tín hiệu "đang soạn" của {@code callerId} tới {@code peerId} trong
     * DM của hai người. Idempotent trong cửa sổ debounce: gọi nhiều lần liên
     * tiếp chỉ phát 1 publish thực sự.
     *
     * @return {@code Mono<Void>} hoàn tất khi publish được gửi đi (hoặc bỏ
     *         qua do rate-limit). Lỗi publish chỉ log, không bubble ra HTTP.
     */
    public Mono<Void> publishTyping(String callerId, String peerId) {
        if (peerId == null || peerId.isBlank()) {
            throw ApiException.badRequest("BAD_REQUEST", "Peer id is required");
        }
        if (peerId.equals(callerId)) {
            throw ApiException.badRequest("BAD_REQUEST", "Cannot send typing to self");
        }
        if (!userRepository.existsById(peerId)) {
            throw ApiException.notFound("Peer not found");
        }

        String dmKey = ChannelNames.dmKey(callerId, peerId);
        if (!rateLimiter.tryAcquire(callerId, dmKey, Instant.now())) {
            log.info("typing.drop user={} dmKey={}", callerId, dmKey);
            return Mono.empty();
        }

        long now = System.currentTimeMillis();
        var dmPayload = TypingDtos.TypingEventPayload.of(callerId, now);
        var systemPayload = TypingDtos.SystemTypingEventPayload.of(callerId, dmKey, now);
        String dmChannel = TYPING_CHANNEL_PREFIX + dmKey;
        String systemChannel = ChannelNames.system(peerId);

        // Publish song song lên 2 kênh:
        // - typing:dm:<dmKey> — cho client đang mở DM tương ứng.
        // - system:<peerId>  — cho client (cùng người nhận) đang ở
        //   conversations list, không subscribe N kênh typing riêng.
        Mono<Void> publishToDm = centrifugoClient.publish(dmChannel, dmPayload)
                .doOnError(e -> log.error("typing.publish failed channel={} err={}", dmChannel, e.getMessage()))
                .onErrorResume(e -> Mono.empty())
                .then();
        Mono<Void> publishToSystem = centrifugoClient.publish(systemChannel, systemPayload)
                .doOnError(e -> log.error("typing.publish failed channel={} err={}", systemChannel, e.getMessage()))
                .onErrorResume(e -> Mono.empty())
                .then();

        return Mono.when(publishToDm, publishToSystem);
    }

    /**
     * Phát tín hiệu "đang soạn" của {@code callerId} trong nhóm {@code roomId}.
     * Khác DM ở chỗ chỉ publish lên MỘT kênh {@code typing:room:{roomId}} mà
     * mọi thành viên đang mở nhóm cùng subscribe — client tự lọc chính mình
     * qua {@code userId} trong payload. Rate-limit theo cặp (caller, roomId).
     *
     * @return {@code Mono<Void>} hoàn tất khi publish được gửi (hoặc bỏ qua do
     *         rate-limit). Lỗi publish chỉ log, không bubble ra HTTP.
     */
    public Mono<Void> publishRoomTyping(String callerId, String roomId) {
        if (roomId == null || roomId.isBlank()) {
            throw ApiException.badRequest("BAD_REQUEST", "Room id is required");
        }
        roomAccessGuard.loadActiveRoom(roomId);
        roomAccessGuard.verifyMembership(callerId, roomId);

        if (!rateLimiter.tryAcquire(callerId, roomId, Instant.now())) {
            log.info("typing.drop user={} roomId={}", callerId, roomId);
            return Mono.empty();
        }

        long now = System.currentTimeMillis();
        String roomChannel = ChannelNames.typingRoom(roomId);

        // Publish song song:
        // - typing:room:<roomId> — cho thành viên đang MỞ nhóm.
        // - system:<memberId>    — cho thành viên đang ở conversations list
        //   (không subscribe typing:room:*), để item nhóm hiện "đang soạn".
        List<Mono<Void>> publishes = new ArrayList<>();
        publishes.add(publishSilently(roomChannel,
                TypingDtos.TypingEventPayload.of(callerId, now)));

        for (ConversationMemberEntity member : memberRepository.findByConversationId(roomId)) {
            if (member.getUserId().equals(callerId)) {
                continue;
            }
            String systemChannel = ChannelNames.system(member.getUserId());
            publishes.add(publishSilently(systemChannel,
                    TypingDtos.SystemRoomTypingEventPayload.of(callerId, roomId, now)));
        }

        return Mono.when(publishes);
    }

    /** Publish một event, log lỗi và nuốt (typing là cosmetic — không bubble ra HTTP). */
    private Mono<Void> publishSilently(String channel, Object payload) {
        return centrifugoClient.publish(channel, payload)
                .doOnError(e -> log.error("typing.publish failed channel={} err={}", channel, e.getMessage()))
                .onErrorResume(e -> Mono.empty())
                .then();
    }
}
