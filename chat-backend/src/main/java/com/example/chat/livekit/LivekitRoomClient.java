package com.example.chat.livekit;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.reactive.function.client.WebClient;

import java.time.Duration;
import java.util.Map;

/**
 * Feature 017 — Gọi RoomService API của LiveKit (Twirp/JSON) khi backend cần
 * chủ động can thiệp media plane: {@code RemoveParticipant} (FR-018 — kick khỏi
 * phòng thì văng khỏi cuộc gọi) và {@code DeleteRoom} (cuộc gọi kết thúc thì
 * đóng phòng). Token admin ký bằng jjwt, scope đúng 1 room (research R2 — chưa
 * đáng thêm SDK).
 */
@Component
public class LivekitRoomClient {

    private static final Logger log = LoggerFactory.getLogger(LivekitRoomClient.class);

    private final WebClient webClient;
    private final LivekitTokenService tokenService;

    public LivekitRoomClient(LivekitProperties props, LivekitTokenService tokenService) {
        this.webClient = WebClient.builder().baseUrl(props.apiUrl()).build();
        this.tokenService = tokenService;
    }

    /**
     * Đá một participant khỏi room. Best-effort fire-and-forget: lỗi chỉ log —
     * trạng thái nghiệp vụ đã do {@code CallLifecycleService} chốt, LiveKit
     * room trống sẽ tự đóng theo {@code empty_timeout}.
     */
    public void removeParticipant(String roomName, String identity) {
        String adminToken = tokenService.generateRoomAdminToken(roomName);
        webClient.post()
                .uri("/twirp/livekit.RoomService/RemoveParticipant")
                .header("Authorization", "Bearer " + adminToken)
                .bodyValue(Map.of("room", roomName, "identity", identity))
                .retrieve()
                .toBodilessEntity()
                .timeout(Duration.ofSeconds(5))
                .doOnError(e -> log.warn(
                        "RemoveParticipant thất bại (room={}, identity={}): {}",
                        roomName, identity, e.toString()))
                .onErrorComplete()
                .subscribe();
    }

    /**
     * Đóng room, ngắt mọi người còn trong đó. Gọi khi cuộc gọi đã chốt ENDED:
     * người chưa nhận được sự kiện {@code call.status} (mất kết nối realtime)
     * sẽ bị LiveKit ngắt và client tự rời màn hình gọi thay vì kẹt lại — room
     * KHÔNG tự đóng theo {@code empty_timeout} vì họ vẫn còn trong đó.
     * Best-effort fire-and-forget như {@link #removeParticipant}.
     */
    public void deleteRoom(String roomName) {
        String adminToken = tokenService.generateRoomAdminToken(roomName);
        webClient.post()
                .uri("/twirp/livekit.RoomService/DeleteRoom")
                .header("Authorization", "Bearer " + adminToken)
                .bodyValue(Map.of("room", roomName))
                .retrieve()
                .toBodilessEntity()
                .timeout(Duration.ofSeconds(5))
                .doOnError(e -> log.warn(
                        "DeleteRoom thất bại (room={}): {}", roomName, e.toString()))
                .onErrorComplete()
                .subscribe();
    }
}
