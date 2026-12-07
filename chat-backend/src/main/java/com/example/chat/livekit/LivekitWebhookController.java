package com.example.chat.livekit;

import com.example.chat.chat.call.CallLifecycleService;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.example.chat.common.ApiException;

import javax.crypto.SecretKey;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Base64;

/**
 * Feature 017 — Nhận sự kiện LiveKit (participant_joined/left, room_finished).
 * Xác thực: header Authorization chứa JWT ký HS256 bằng API secret, claim
 * {@code sha256} là hash body — chặn cả giả mạo lẫn thay đổi nội dung.
 * Xử lý idempotent — sự kiện trùng không đổi trạng thái lần hai (SC-004).
 */
@RestController
@RequestMapping("/api/livekit")
public class LivekitWebhookController {

    private static final Logger log = LoggerFactory.getLogger(LivekitWebhookController.class);
    private static final String ROOM_PREFIX = "call-";

    private final CallLifecycleService callService;
    private final ObjectMapper objectMapper;
    private final SecretKey webhookKey;

    public LivekitWebhookController(CallLifecycleService callService,
                                    ObjectMapper objectMapper,
                                    LivekitProperties props) {
        this.callService = callService;
        this.objectMapper = objectMapper;
        this.webhookKey = Keys.hmacShaKeyFor(props.apiSecret().getBytes(StandardCharsets.UTF_8));
    }

    @PostMapping("/webhook")
    public void receive(@RequestBody String rawBody,
                        @RequestHeader(name = "Authorization", required = false) String token) {
        verifySignature(rawBody, token);

        JsonNode event;
        try {
            event = objectMapper.readTree(rawBody);
        } catch (Exception e) {
            throw ApiException.badRequest("INVALID_WEBHOOK", "Body không phải JSON");
        }

        String eventType = event.path("event").asText("");
        String roomName = event.path("room").path("name").asText("");
        if (!roomName.startsWith(ROOM_PREFIX)) {
            return; // room không thuộc feature call — bỏ qua an toàn
        }
        String callId = roomName.substring(ROOM_PREFIX.length());
        String identity = event.path("participant").path("identity").asText("");

        switch (eventType) {
            case "participant_joined" -> {
                log.info("[CALL-WH] participant_joined call={} user={}", callId, identity);
                callService.onParticipantJoined(callId, identity);
            }
            case "participant_left" -> {
                // LiveKit gửi disconnect reason trong participant.disconnectReason;
                // rớt mạng (không chủ động) → giữ grace 30s cho reconnect (FR-012).
                String reason = event.path("participant").path("disconnectReason").asText("");
                boolean isDisconnection = !"CLIENT_INITIATED".equals(reason);
                // Mức INFO: đây là đầu vào DUY NHẤT khiến cuộc gọi 1-1 bị chốt kết
                // thúc mà không ai bấm cúp máy — không log thì không truy được.
                log.info("[CALL-WH] participant_left call={} user={} reason={} coiNhưRớtMạng={}",
                        callId, identity, reason.isBlank() ? "(rỗng)" : reason, isDisconnection);
                callService.onParticipantLeft(callId, identity, isDisconnection);
            }
            case "room_finished" -> {
                log.info("[CALL-WH] room_finished call={}", callId);
                callService.onRoomFinished(callId);
            }
            default -> log.debug("Bỏ qua webhook LiveKit không dùng tới: {}", eventType);
        }
    }

    /** JWT hợp lệ + claim sha256 khớp body; sai → 401 (không lộ chi tiết). */
    private void verifySignature(String rawBody, String token) {
        if (token == null || token.isBlank()) {
            throw ApiException.unauthorized("Thiếu chữ ký webhook");
        }
        try {
            Claims claims = Jwts.parser()
                    .verifyWith(webhookKey)
                    .build()
                    .parseSignedClaims(token.replaceFirst("^Bearer ", ""))
                    .getPayload();
            String expectedHash = claims.get("sha256", String.class);
            byte[] actual = MessageDigest.getInstance("SHA-256")
                    .digest(rawBody.getBytes(StandardCharsets.UTF_8));
            String actualHash = Base64.getEncoder().encodeToString(actual);
            if (expectedHash == null || !MessageDigest.isEqual(
                    expectedHash.getBytes(StandardCharsets.UTF_8),
                    actualHash.getBytes(StandardCharsets.UTF_8))) {
                throw ApiException.unauthorized("Chữ ký webhook không hợp lệ");
            }
        } catch (ApiException e) {
            throw e;
        } catch (Exception e) {
            throw ApiException.unauthorized("Chữ ký webhook không hợp lệ");
        }
    }
}
