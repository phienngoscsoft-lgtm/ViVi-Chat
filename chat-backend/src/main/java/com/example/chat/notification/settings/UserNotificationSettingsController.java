package com.example.chat.notification.settings;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Cài đặt thông báo của chính người đang đăng nhập. Cài đặt theo TÀI KHOẢN nên
 * mọi thiết bị dùng chung một giá trị, và đường push ở backend cũng đọc đúng
 * giá trị này (xem {@code PushNotificationService}).
 */
@RestController
@RequestMapping("/api/me/notification-settings")
public class UserNotificationSettingsController {

    private final UserNotificationSettingsService service;

    public UserNotificationSettingsController(UserNotificationSettingsService service) {
        this.service = service;
    }

    @GetMapping
    public UserNotificationSettingsDtos.SettingsResponse get(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return UserNotificationSettingsDtos.SettingsResponse.from(service.findByUserId(userId));
    }

    /** Idempotent — gửi lại cùng giá trị không đổi gì ngoài {@code updated_at}. */
    @PutMapping
    public UserNotificationSettingsDtos.SettingsResponse update(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody UserNotificationSettingsDtos.UpdateRequest body) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return UserNotificationSettingsDtos.SettingsResponse.from(
                service.update(userId, body.toSettings()));
    }
}
