package com.example.chat.appupdate;

import com.example.chat.notification.DeviceTokenEntity;
import com.example.chat.notification.DeviceTokenService;
import com.example.chat.notification.PushNotificationService;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.stream.IntStream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("Push báo bản mới (AppReleasePushRunner)")
class AppReleasePushRunnerTest {

    private DeviceTokenService deviceTokenService;
    private PushNotificationService pushNotificationService;
    private AppReleasePushRunner runner;

    @BeforeEach
    void setUp() {
        deviceTokenService = mock(DeviceTokenService.class);
        pushNotificationService = mock(PushNotificationService.class);
        runner = new AppReleasePushRunner(
                deviceTokenService, pushNotificationService, new ObjectMapper());
    }

    @Nested
    @DisplayName("Nền tảng nhận được push")
    class PushablePlatform {

        @Test
        @DisplayName("Android và iOS nhận được push")
        void mobilePlatforms_arePushable() {
            assertThat(AppReleasePushRunner.isPushablePlatform(AppPlatform.ANDROID)).isTrue();
            assertThat(AppReleasePushRunner.isPushablePlatform(AppPlatform.IOS)).isTrue();
        }

        @Test
        @DisplayName("Desktop và web không có FCM → không nhận được push")
        void desktopAndWeb_areNotPushable() {
            assertThat(AppReleasePushRunner.isPushablePlatform(AppPlatform.WINDOWS)).isFalse();
            assertThat(AppReleasePushRunner.isPushablePlatform(AppPlatform.MACOS)).isFalse();
            assertThat(AppReleasePushRunner.isPushablePlatform(AppPlatform.LINUX)).isFalse();
            assertThat(AppReleasePushRunner.isPushablePlatform(AppPlatform.WEB)).isFalse();
        }
    }

    @Nested
    @DisplayName("Gửi push")
    class Sending {

        @Test
        @DisplayName("Chỉ máy đang chạy bản cũ mới nhận push")
        void run_sendsOnlyToOutdatedDevices() throws Exception {
            // given — hai máy Android còn chạy bản cũ hơn 3
            when(deviceTokenService.getOutdatedTokensOnPlatform("android", 3))
                    .thenReturn(List.of(deviceToken("tok-a", 1), deviceToken("tok-b", 2)));

            // when
            runner.run(payloadJson("android", "1.1.0", 3));

            // then
            @SuppressWarnings("unchecked")
            ArgumentCaptor<List<String>> tokens = ArgumentCaptor.forClass(List.class);
            verify(pushNotificationService)
                    .sendDeviceBroadcast(tokens.capture(), anyString(), anyString(), any());
            assertThat(tokens.getValue()).containsExactly("tok-a", "tok-b");
        }

        @Test
        @DisplayName("Không máy nào lạc hậu → không gọi FCM")
        void run_noOutdatedDevices_doesNotSend() throws Exception {
            when(deviceTokenService.getOutdatedTokensOnPlatform(anyString(), anyInt()))
                    .thenReturn(List.of());

            runner.run(payloadJson("android", "1.1.0", 3));

            verify(pushNotificationService, never())
                    .sendDeviceBroadcast(any(), anyString(), anyString(), any());
        }

        @Test
        @DisplayName("Nội dung push mang số bản mới và loại app_update")
        void run_payloadCarriesVersionAndType() throws Exception {
            when(deviceTokenService.getOutdatedTokensOnPlatform("ios", 3))
                    .thenReturn(List.of(deviceToken("tok-a", 2)));

            runner.run(payloadJson("ios", "1.1.0", 3));

            ArgumentCaptor<String> body = ArgumentCaptor.forClass(String.class);
            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> data = ArgumentCaptor.forClass(Map.class);
            verify(pushNotificationService)
                    .sendDeviceBroadcast(any(), anyString(), body.capture(), data.capture());

            assertThat(body.getValue()).contains("1.1.0");
            assertThat(data.getValue())
                    .as("client phân loại push theo trường type")
                    .containsEntry("type", "app_update")
                    .containsEntry("platform", "ios");
        }

        @Test
        @DisplayName("Trên 500 thiết bị → chia lô, vì FCM không nhận nhiều hơn thế mỗi lần")
        void run_splitsIntoBatchesOf500() throws Exception {
            var manyTokens = IntStream.range(0, 1001)
                    .mapToObj(i -> deviceToken("tok-" + i, 1))
                    .toList();
            when(deviceTokenService.getOutdatedTokensOnPlatform("android", 3))
                    .thenReturn(manyTokens);

            runner.run(payloadJson("android", "1.1.0", 3));

            verify(pushNotificationService, times(3))
                    .sendDeviceBroadcast(any(), anyString(), anyString(), any());
        }
    }

    private String payloadJson(String platform, String versionName, int versionCode) {
        return """
                {"platform":"%s","versionName":"%s","versionCode":%d}
                """.formatted(platform, versionName, versionCode);
    }

    private DeviceTokenEntity deviceToken(String token, int appVersion) {
        return new DeviceTokenEntity(token, "u_someone", "android", Instant.now(), appVersion);
    }
}
