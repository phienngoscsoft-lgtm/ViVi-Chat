package com.example.chat.notification;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.notification.voip.VoipPushService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/devices")
public class DeviceTokenController {

    /**
     * Token PushKit là dãy byte do APNs cấp, app gửi lên ở dạng hex. Chặn ở đây vì giá
     * trị này được ghép thẳng vào đường dẫn request tới APNs. Trần độ dài khớp cột
     * {@code device_tokens.voip_token}.
     */
    private static final String VOIP_TOKEN_PATTERN = "[0-9a-fA-F]{32,200}";

    private final DeviceTokenService deviceTokenService;
    private final VoipPushService voipPushService;

    public DeviceTokenController(DeviceTokenService deviceTokenService, VoipPushService voipPushService) {
        this.deviceTokenService = deviceTokenService;
        this.voipPushService = voipPushService;
    }

    @PostMapping("/register")
    public RegisterDeviceTokenResponse registerToken(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @RequestAttribute(name = AuthFilter.SESSION_ID_ATTR, required = false) String sessionId,
            @Valid @RequestBody RegisterDeviceTokenRequest req) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        deviceTokenService.registerDevice(userId, sessionId,
                new DeviceRegistration(req.token(), req.platform(), req.appVersion(), req.voipToken()));
        return new RegisterDeviceTokenResponse(voipPushService.isEnabled());
    }

    @PostMapping("/unregister")
    public void unregisterToken(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody UnregisterDeviceTokenRequest req) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        deviceTokenService.unregisterToken(userId, req.token());
    }

    /**
     * @param appVersion versionCode của bản app trên máy này. Không bắt buộc: bản app
     *                   ra đời trước tính năng "báo có bản mới" không gửi trường này,
     *                   và chúng vẫn phải đăng ký được token như cũ.
     * @param voipToken  token PushKit (VoIP) của iPhone, dạng hex. Không bắt buộc: Android
     *                   không có, và iPhone gửi sau khi PushKit cấp xong.
     */
    public record RegisterDeviceTokenRequest(
            @NotBlank String token,
            // Chỉ app di động đăng ký push. Khớp CHECK device_tokens_platform_check (V77):
            // giá trị lạ phải nhận 400 ở đây, không phải 500 từ DB.
            @NotBlank @Pattern(regexp = "android|ios", message = "platform phải là android hoặc ios")
            String platform,
            Integer appVersion,
            @Pattern(regexp = VOIP_TOKEN_PATTERN, message = "voipToken phải là chuỗi hex")
            String voipToken
    ) {}

    /**
     * @param voipPushEnabled máy chủ này có gửi được push VoIP không. iPhone dựa vào đây
     *                        để biết cuộc gọi đến sẽ do màn hình cuộc gọi của hệ thống
     *                        (CallKit) đổ chuông, hay app phải tự đổ chuông như trước.
     */
    public record RegisterDeviceTokenResponse(boolean voipPushEnabled) {}

    public record UnregisterDeviceTokenRequest(
            @NotBlank String token
    ) {}
}
