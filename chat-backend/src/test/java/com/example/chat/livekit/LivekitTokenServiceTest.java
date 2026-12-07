package com.example.chat.livekit;

import com.fasterxml.jackson.databind.ObjectMapper;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;

@DisplayName("LivekitTokenService — ký access token JWT cho LiveKit")
class LivekitTokenServiceTest {

    private static final String API_KEY = "app-chat-key";
    private static final String API_SECRET = "unit-test-livekit-secret-please-32-bytes!!";
    private static final int TTL_SECONDS = 120;

    private LivekitTokenService tokenService;

    @BeforeEach
    void setUp() {
        var props = new LivekitProperties(
                "ws://localhost:7880", "http://localhost:7880",
                API_KEY, API_SECRET, TTL_SECONDS);
        tokenService = new LivekitTokenService(props, new ObjectMapper());
    }

    private Claims decode(String token) {
        return Jwts.parser()
                .verifyWith(Keys.hmacShaKeyFor(API_SECRET.getBytes()))
                .build()
                .parseSignedClaims(token)
                .getPayload();
    }

    @Test
    @DisplayName("Token join room chứa iss=apiKey, sub=userId, grant roomJoin đúng 1 room")
    void generateRoomJoinToken_validInput_containsExpectedClaims() {
        // given — user muốn vào room cuộc gọi call-abc
        String token = tokenService.generateRoomJoinToken("u_alice", "Alice", "call-abc", null);

        // when
        Claims claims = decode(token);

        // then
        assertThat(claims.getIssuer()).isEqualTo(API_KEY);
        assertThat(claims.getSubject()).isEqualTo("u_alice");
        assertThat(claims.get("name")).isEqualTo("Alice");
        @SuppressWarnings("unchecked")
        Map<String, Object> video = claims.get("video", Map.class);
        assertThat(video)
                .as("grant video phải cho roomJoin đúng room được cấp, không hơn")
                .containsEntry("roomJoin", true)
                .containsEntry("room", "call-abc")
                .doesNotContainKey("roomAdmin");
    }

    @Test
    @DisplayName("Có avatarUrl → claim metadata là JSON {\"avatarUrl\":...} để LiveKit mang theo participant")
    void generateRoomJoinToken_withAvatarUrl_addsMetadataClaim() {
        // given — user có avatar 256px
        String avatarUrl = "http://localhost:9000/avatars/user/key-123/large.png";

        // when
        Claims claims = decode(
                tokenService.generateRoomJoinToken("u_alice", "Alice", "call-abc", avatarUrl));

        // then — metadata là JSON string chứa đúng avatarUrl
        assertThat(claims.get("metadata", String.class))
                .as("metadata phải là JSON string để LiveKit forward vào participant.metadata")
                .isEqualTo("{\"avatarUrl\":\"" + avatarUrl + "\"}");
    }

    @Test
    @DisplayName("Không có avatarUrl (user chưa có avatar) → không thêm claim metadata")
    void generateRoomJoinToken_nullAvatarUrl_omitsMetadataClaim() {
        Claims claims = decode(
                tokenService.generateRoomJoinToken("u_alice", "Alice", "call-abc", null));

        assertThat(claims).doesNotContainKey("metadata");
    }

    @Test
    @DisplayName("Token join room hết hạn đúng TTL cấu hình (~120s) — FR-017/R5: token ngắn hạn")
    void generateRoomJoinToken_ttl_matchesConfiguredSeconds() {
        String token = tokenService.generateRoomJoinToken("u_alice", "Alice", "call-abc", null);

        Claims claims = decode(token);

        var lifetime = Duration.between(
                claims.getIssuedAt().toInstant(), claims.getExpiration().toInstant());
        assertThat(lifetime).isEqualTo(Duration.ofSeconds(TTL_SECONDS));
        assertThat(claims.getExpiration().toInstant())
                .as("token phải còn hạn ngay sau khi ký")
                .isAfter(Instant.now());
    }

    @Test
    @DisplayName("Token admin (kick participant) có grant roomAdmin, không có roomJoin")
    void generateRoomAdminToken_validRoom_grantsRoomAdminOnly() {
        String token = tokenService.generateRoomAdminToken("call-abc");

        Claims claims = decode(token);

        @SuppressWarnings("unchecked")
        Map<String, Object> video = claims.get("video", Map.class);
        assertThat(video)
                .containsEntry("roomAdmin", true)
                .containsEntry("room", "call-abc")
                .doesNotContainKey("roomJoin");
    }
}
