package com.example.chat.presence;

import com.example.chat.common.ApiException;
import com.example.chat.auth.AuthFilter;
import com.example.chat.presence.PresenceDtos.PresenceListResponse;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.Arrays;
import java.util.List;

/**
 * Feature 036 — Nguồn chân lý cho trạng thái hoạt động. Mọi nền tảng đọc chung
 * endpoint này thay vì tự suy từ tín hiệu realtime của riêng mình (FR-001).
 */
@RestController
public class PresenceController {

    private static final String USER_ID_SEPARATOR = ",";

    private final PresenceService service;
    private final int maxBatchSize;

    public PresenceController(PresenceService service, PresenceProperties props) {
        this.service = service;
        this.maxBatchSize = props.maxBatchSize();
    }

    @GetMapping("/api/presence")
    public PresenceListResponse presence(
            @RequestParam("userIds") String userIdsCsv,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String viewerId) {
        if (viewerId == null) throw ApiException.unauthorized("Missing or invalid token");

        List<String> userIds = parseUserIds(userIdsCsv);
        if (userIds.isEmpty()) {
            throw ApiException.badRequest("VALIDATION_FAILED", "userIds không được rỗng");
        }
        if (userIds.size() > maxBatchSize) {
            throw ApiException.badRequest("VALIDATION_FAILED",
                    "Số lượng userIds vượt quá giới hạn cho phép (" + maxBatchSize + ")");
        }
        return service.presenceFor(viewerId, userIds);
    }

    private static List<String> parseUserIds(String userIdsCsv) {
        if (userIdsCsv == null || userIdsCsv.isBlank()) {
            return List.of();
        }
        return Arrays.stream(userIdsCsv.split(USER_ID_SEPARATOR))
                .map(String::trim)
                .filter(id -> !id.isEmpty())
                .toList();
    }
}
