package com.example.chat.centrifugo;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.room.RoomAccessGuard;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
@RequestMapping("/api/centrifugo")
public class CentrifugoTokenController {

    private final CentrifugoJwtService jwtService;
    private final RoomAccessGuard roomAccessGuard;
    private final CentrifugoProperties centrifugoProperties;

    public CentrifugoTokenController(CentrifugoJwtService jwtService, RoomAccessGuard roomAccessGuard, CentrifugoProperties centrifugoProperties) {
        this.jwtService = jwtService;
        this.roomAccessGuard = roomAccessGuard;
        this.centrifugoProperties = centrifugoProperties;
    }

    @GetMapping("/token")
    public Map<String, Object> token(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return Map.of(
                "token", jwtService.generateConnectionToken(userId),
                "wsUrl", centrifugoProperties.wsUrl()
        );
    }

    @GetMapping("/subscribe-token")
    public Map<String, Object> subscribeToken(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @RequestParam("channel") String channel
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        if (channel == null || channel.isBlank()) {
            throw ApiException.badRequest("BAD_REQUEST", "Channel name is required");
        }

        boolean authorized = false;

        if (channel.startsWith("chat:dm:")) {
            String suffix = channel.substring("chat:dm:".length());
            if (isUserInChannel(userId, suffix)) {
                authorized = true;
            }
        } else if (channel.startsWith("chat:room:")) {
            String roomId = channel.substring("chat:room:".length());
            try {
                roomAccessGuard.verifyMembership(userId, roomId);
                authorized = true;
            } catch (ApiException e) {
                // Not a member or room not found
            }
        } else if (channel.startsWith("typing:dm:")) {
            String suffix = channel.substring("typing:dm:".length());
            if (isUserInChannel(userId, suffix)) {
                authorized = true;
            }
        } else if (channel.startsWith("typing:room:")) {
            String roomId = channel.substring("typing:room:".length());
            try {
                roomAccessGuard.verifyMembership(userId, roomId);
                authorized = true;
            } catch (ApiException e) {
                // Not a member or room not found
            }
        } else if (channel.equals(ChannelNames.self(userId))) {
            // Feature 030 — kho cá nhân. Kênh chỉ có một thành viên là chính chủ, nên
            // so khớp trực tiếp userId là đủ, không cần tra bảng thành viên.
            //
            // Thiếu nhánh này thì `MyDocumentsMessageService` vẫn publish lên kênh mà
            // không client nào subscribe nổi: mọi yêu cầu token rơi xuống 403 và client
            // thử lại vô hạn — kho cá nhân mất realtime, kèm một tràng request đỏ.
            authorized = true;
        } else if (channel.equals("system:" + userId)) {
            authorized = true;
        }

        if (!authorized) {
            throw ApiException.forbidden("FORBIDDEN", "Not authorized to subscribe to this channel");
        }

        String token = jwtService.generateSubscriptionToken(userId, channel);
        return Map.of("token", token);
    }

    private boolean isUserInChannel(String userId, String suffix) {
        if (userId == null || suffix == null) {
            return false;
        }
        return suffix.startsWith(userId + "_") || suffix.endsWith("_" + userId);
    }
}
