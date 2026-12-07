package com.example.chat.chat.pin;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;

/**
 * Pin tin nhắn:
 *  - PUT /api/chat/messages/{messageId}/pin body `{pinned: bool}` để ghim/bỏ ghim
 *    (dùng chung cho cả DM lẫn nhóm).
 *  - GET /api/chat/dm/{peerId}/pins để lấy danh sách pin của một hội thoại 1-1.
 *  - GET /api/rooms/{roomId}/pins để lấy danh sách pin + dấu vết ghim của một nhóm.
 *
 * Đặt chung một controller để các method có chung scope nghiệp vụ (pin).
 */
@RestController
public class PinController {

    /**
     * Feature 025 (FR-006a) — Trần thao tác ghim/bỏ ghim mỗi phút cho mỗi người.
     *
     * Trong nhóm, mỗi lần ghim đều phát realtime tới toàn bộ thành viên VÀ chèn
     * một dấu vết vĩnh viễn vào lịch sử chat chung, nên một người bấm liên tục
     * có thể làm ngập dòng thời gian của cả nhóm. Ngưỡng đặt cao hơn nhiều lần
     * thao tác thật để không cản người dùng bình thường.
     */
    private static final int PIN_TOGGLES_PER_MINUTE = 30;

    private final PinService pinService;

    public PinController(PinService pinService) {
        this.pinService = pinService;
    }

    @PutMapping("/api/chat/messages/{messageId}/pin")
    @RateLimit(type = RateLimitType.USER,
            capacity = PIN_TOGGLES_PER_MINUTE,
            refillTokens = PIN_TOGGLES_PER_MINUTE,
            refillSeconds = 60)
    public PinDtos.PinStateResponse setPin(
            @PathVariable String messageId,
            @Valid @RequestBody PinDtos.SetPinRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pinService.setPin(userId, messageId, body.pinned());
    }

    @GetMapping("/api/chat/dm/{peerId}/pins")
    public PinDtos.PinsResponse listForDm(
            @PathVariable String peerId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pinService.listPinsForDm(userId, peerId);
    }

    /**
     * Feature 025 — `from` / `before` (epoch millis, đều tuỳ chọn) khoanh cửa sổ
     * lấy dấu vết ghim, để client dựng đúng dòng thời gian cho từng trang lịch
     * sử. Bỏ trống cả hai ⇒ lấy toàn bộ dấu vết của nhóm.
     */
    @GetMapping("/api/rooms/{roomId}/pins")
    public PinDtos.RoomPinsResponse listForRoom(
            @PathVariable String roomId,
            @RequestParam(required = false) Long from,
            @RequestParam(required = false) Long before,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return pinService.listPinsForRoom(userId, roomId, epochMillisOrNull(from), epochMillisOrNull(before));
    }

    private static Instant epochMillisOrNull(Long epochMillis) {
        return epochMillis == null ? null : Instant.ofEpochMilli(epochMillis);
    }
}
