package com.example.chat.chat.room.settings;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 029 — Cấu hình quyền & hiển thị của nhóm.
 * Tham chiếu OpenAPI: specs/029-room-permissions/contracts/room-settings-api.yaml.
 */
@RestController
@RequestMapping("/api/rooms/{roomId}/settings")
public class RoomSettingsController {

    private final RoomSettingsService settingsService;

    public RoomSettingsController(RoomSettingsService settingsService) {
        this.settingsService = settingsService;
    }

    /** GET — mọi thành viên đọc được (FR-005). */
    @GetMapping
    public RoomSettingsDtos.RoomSettingsDto get(
            @PathVariable String roomId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return settingsService.get(userId, roomId);
    }

    /** PUT — chỉ trưởng/phó nhóm (FR-006). Ghi trọn bộ bảy cờ. */
    @PutMapping
    public RoomSettingsDtos.RoomSettingsDto update(
            @PathVariable String roomId,
            @Valid @RequestBody RoomSettingsDtos.RoomSettingsDto body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return settingsService.update(userId, roomId, body);
    }
}
