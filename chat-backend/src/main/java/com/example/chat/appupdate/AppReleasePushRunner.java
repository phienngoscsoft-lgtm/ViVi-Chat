package com.example.chat.appupdate;

import com.example.chat.common.task.BackgroundTaskRunner;
import com.example.chat.notification.DeviceTokenEntity;
import com.example.chat.notification.DeviceTokenService;
import com.example.chat.notification.PushNotificationService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.util.List;
import java.util.Map;

/**
 * Báo "đã có bản mới" tới những máy đang chạy bản cũ, sau khi admin công bố.
 *
 * <p>Chạy qua hàng đợi tác vụ nền chứ không gửi thẳng trong lời gọi công bố: gửi
 * FCM cho hàng nghìn thiết bị là việc mạng dài, để trong transaction sẽ giữ kết
 * nối DB mở suốt thời gian đó.
 *
 * <p>Chỉ tới được Android và iOS — Windows/macOS/Linux/Web không có FCM, những
 * nền tảng đó chỉ thấy dải thông báo khi mở app.
 */
@Component
public class AppReleasePushRunner implements BackgroundTaskRunner {

    public static final String TASK_TYPE = "APP_RELEASE_PUSH";

    /** Trần thiết bị mỗi lần gọi FCM — sendEachForMulticast không nhận quá 500 token. */
    private static final int FCM_MULTICAST_BATCH_SIZE = 500;

    private static final Logger log = LoggerFactory.getLogger(AppReleasePushRunner.class);

    private final DeviceTokenService deviceTokenService;
    private final PushNotificationService pushNotificationService;
    private final ObjectMapper objectMapper;

    public AppReleasePushRunner(DeviceTokenService deviceTokenService,
                                PushNotificationService pushNotificationService,
                                ObjectMapper objectMapper) {
        this.deviceTokenService = deviceTokenService;
        this.pushNotificationService = pushNotificationService;
        this.objectMapper = objectMapper;
    }

    /**
     * @param platform    nền tảng vừa công bố bản mới
     * @param versionName số hiển thị cho người dùng (1.1.0)
     * @param versionCode số so sánh — máy nào thấp hơn số này là máy cần biết
     */
    public record Payload(String platform, String versionName, int versionCode) {}

    @Override
    public String getTaskType() {
        return TASK_TYPE;
    }

    @Override
    public void run(String payloadJson) throws Exception {
        Payload payload = objectMapper.readValue(payloadJson, Payload.class);

        List<String> tokens = deviceTokenService
                .getOutdatedTokensOnPlatform(payload.platform(), payload.versionCode())
                .stream()
                .map(DeviceTokenEntity::getToken)
                .toList();
        if (tokens.isEmpty()) {
            log.info("Không có thiết bị {} nào chạy bản cũ hơn {} — bỏ push",
                    payload.platform(), payload.versionCode());
            return;
        }

        Map<String, String> data = Map.of(
                "type", "app_update",
                "platform", payload.platform(),
                "versionCode", String.valueOf(payload.versionCode()));

        for (int from = 0; from < tokens.size(); from += FCM_MULTICAST_BATCH_SIZE) {
            int to = Math.min(from + FCM_MULTICAST_BATCH_SIZE, tokens.size());
            pushNotificationService.sendDeviceBroadcast(
                    tokens.subList(from, to),
                    "Đã có bản cập nhật",
                    "Phiên bản %s đã sẵn sàng. Mở ứng dụng để tải về.".formatted(payload.versionName()),
                    data);
        }
    }

    /** Nền tảng có nhận được push hay không — chỉ Android/iOS đi qua FCM. */
    public static boolean isPushablePlatform(AppPlatform platform) {
        return platform == AppPlatform.ANDROID || platform == AppPlatform.IOS;
    }
}
