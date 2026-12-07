package com.example.chat.livekit;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.springframework.stereotype.Service;

import javax.crypto.SecretKey;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Date;
import java.util.Map;

/**
 * Ký access token JWT cho LiveKit (khuôn {@link com.example.chat.centrifugo.CentrifugoJwtService}).
 * Không dùng SDK LiveKit — token chỉ là JWT HS256 với claim `video` (grant),
 * `iss` = API key, `sub` = identity (research R2).
 */
@Service
public class LivekitTokenService {

    private final SecretKey key;
    private final LivekitProperties props;
    private final ObjectMapper objectMapper;

    public LivekitTokenService(LivekitProperties props, ObjectMapper objectMapper) {
        this.key = Keys.hmacShaKeyFor(props.apiSecret().getBytes());
        this.props = props;
        this.objectMapper = objectMapper;
    }

    /**
     * Token cho user join đúng một room cuộc gọi. TTL ngắn (mặc định 120s) —
     * chỉ đủ để join; đã trong room thì token hết hạn không ảnh hưởng (FR-017, R5).
     *
     * <p>{@code avatarUrl} (nếu có) được nhét vào claim top-level {@code metadata}
     * dưới dạng JSON string {@code {"avatarUrl":"..."}}. LiveKit forward metadata
     * này vào {@code participant.metadata} cho mọi client trong phòng, để mỗi
     * người tự mang avatar của mình — avatar hiển thị nhất quán ở mọi máy.
     */
    public String generateRoomJoinToken(String userId, String displayName, String roomName,
                                        String avatarUrl) {
        Instant now = Instant.now();
        var builder = Jwts.builder()
                .issuer(props.apiKey())
                .subject(userId)
                .claim("name", displayName)
                .claim("video", Map.of(
                        "roomJoin", true,
                        "room", roomName))
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(props.tokenTtlSeconds(), ChronoUnit.SECONDS)));
        if (avatarUrl != null) {
            builder.claim("metadata", toMetadataJson(avatarUrl));
        }
        return builder.signWith(key, Jwts.SIG.HS256).compact();
    }

    /** LiveKit yêu cầu metadata là string → serialize map thành JSON để escape URL an toàn. */
    private String toMetadataJson(String avatarUrl) {
        try {
            return objectMapper.writeValueAsString(Map.of("avatarUrl", avatarUrl));
        } catch (JsonProcessingException e) {
            throw new IllegalStateException("Không serialize được metadata avatar cho LiveKit token", e);
        }
    }

    /**
     * Token admin cho backend gọi RoomService API (kick participant — FR-018).
     * Grant `roomAdmin` giới hạn đúng room cần thao tác.
     */
    public String generateRoomAdminToken(String roomName) {
        Instant now = Instant.now();
        return Jwts.builder()
                .issuer(props.apiKey())
                .subject("chat-backend")
                .claim("video", Map.of(
                        "roomAdmin", true,
                        "room", roomName))
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(props.tokenTtlSeconds(), ChronoUnit.SECONDS)))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }
}
