package com.example.chat.auth;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.notification.DeviceTokenJpaRepository;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Giới hạn số thiết bị đăng nhập cùng lúc ({@code app.jwt.max-devices} = 5 trong hồ sơ test).
 *
 * <p>Điều cốt lõi được kiểm ở đây: máy bị đẩy ra phải chết NGAY — access token còn hạn
 * của nó không gọi được API nữa — chứ không chỉ mất refresh token rồi sống tiếp tới hết
 * TTL access token như trước.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Giới hạn số thiết bị đăng nhập cùng lúc (AuthLimitDevicesIT)")
class AuthLimitDevicesIT {

    private static final int MAX_DEVICES = 5;
    private static final String USERNAME = "alice";
    private static final String PASSWORD = "secret123";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private RefreshTokenJpaRepository refreshTokenJpa;
    @Autowired private DeviceTokenJpaRepository deviceTokenJpa;
    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;

    @BeforeEach
    void setUp() throws Exception {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        deviceTokenJpa.deleteAll();
        refreshTokenJpa.deleteAll();
        userJpa.deleteAll();
        when(centrifugoClient.disconnect(anyString())).thenReturn(Mono.just(Map.of()));

        var registered = readJson(mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "username", USERNAME, "password", PASSWORD, "displayName", "Alice"))))
                .andExpect(status().isOk()));
        aliceId = registered.get("user").get("id").asText();
        // Phiên của lần đăng ký không thuộc kịch bản nào — bỏ để mỗi test tự đếm máy từ 0.
        refreshTokenJpa.deleteAll();
    }

    @Nested
    @DisplayName("Đăng nhập máy thứ 6")
    class SixthDeviceSignsIn {

        @Test
        @DisplayName("Access token còn hạn của máy lâu không dùng nhất (chưa máy nào refresh: máy đăng nhập sớm nhất) → 403 SESSION_REVOKED, lý do DEVICE_LIMIT_REACHED")
        void oldestDevice_accessTokenRejectedAtOnce() throws Exception {
            // given
            List<Device> devices = signInDevices(MAX_DEVICES);

            // when
            signIn();

            // then
            callMe(devices.get(0))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE))
                    .andExpect(jsonPath("$.revocationReason").value("DEVICE_LIMIT_REACHED"))
                    .andExpect(jsonPath("$.revokedAt").isNotEmpty());
        }

        @Test
        @DisplayName("Bốn máy còn lại và máy mới vẫn gọi API bình thường")
        void otherDevices_keepWorking() throws Exception {
            List<Device> devices = signInDevices(MAX_DEVICES);

            Device newest = signIn();

            for (Device survivor : devices.subList(1, MAX_DEVICES)) {
                callMe(survivor).andExpect(status().isOk());
            }
            callMe(newest).andExpect(status().isOk());
            assertThat(activeSessionCount()).isEqualTo(MAX_DEVICES);
        }

        @Test
        @DisplayName("Refresh token của máy bị đá → 401, không tự gia hạn phiên được")
        void oldestDevice_refreshRejected() throws Exception {
            List<Device> devices = signInDevices(MAX_DEVICES);

            signIn();

            refresh(devices.get(0).refreshToken()).andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Chỉ gỡ máy nhận push của phiên bị đá; máy khác vẫn nhận push")
        void oldestDevice_pushRegistrationRemoved() throws Exception {
            // given — máy 1 và máy 2 đều đăng ký nhận push
            List<Device> devices = signInDevices(MAX_DEVICES);
            registerPush(devices.get(0), "fcm-oldest-phone");
            registerPush(devices.get(1), "fcm-second-phone");

            // when
            signIn();

            // then
            assertThat(deviceTokenJpa.existsById("fcm-oldest-phone"))
                    .as("máy bị đá không được tiếp tục nhận nội dung tin nhắn trên màn khoá").isFalse();
            assertThat(deviceTokenJpa.existsById("fcm-second-phone")).isTrue();
        }

        @Test
        @DisplayName("Ngắt realtime của người dùng để máy bị đá phải xin lại token kết nối (và nhận 403)")
        void disconnectsRealtime() throws Exception {
            signInDevices(MAX_DEVICES);

            signIn();

            verify(centrifugoClient, atLeastOnce()).disconnect(aliceId);
        }
    }

    @Nested
    @DisplayName("Xoay vòng refresh token")
    class RefreshRotation {

        @Test
        @DisplayName("Refresh không chiếm thêm suất: 5 máy refresh xong vẫn đủ 5 phiên, không ai bị đá")
        void refresh_doesNotConsumeDeviceSlot() throws Exception {
            List<Device> devices = signInDevices(MAX_DEVICES);

            for (Device device : devices) {
                refresh(device.refreshToken()).andExpect(status().isOk());
            }

            assertThat(activeSessionCount()).isEqualTo(MAX_DEVICES);
            for (Device device : devices) {
                callMe(device).andExpect(status().isOk());
            }
        }

        @Test
        @DisplayName("Access token mới sau refresh vẫn thuộc phiên cũ; token gốc hết dùng được khi máy đã dùng token mới")
        void refresh_keepsSessionAndRetiresOldToken() throws Exception {
            // given
            Device device = signIn();
            Device refreshed = deviceFrom(readJson(refresh(device.refreshToken()).andExpect(status().isOk())));

            // when — máy đã nhận token mới và dùng nó
            refresh(refreshed.refreshToken()).andExpect(status().isOk());

            // then
            callMe(refreshed).andExpect(status().isOk());
            refresh(device.refreshToken()).andExpect(status().isUnauthorized());
            assertThat(activeSessionCount()).isEqualTo(1);
        }

        @Test
        // Prod 12/2026: đăng nhập lại trên điện thoại đá mất máy tính đang dùng hằng ngày
        @DisplayName("Máy bị đẩy ra là máy lâu không dùng nhất, không phải máy đăng nhập sớm nhất mà vẫn đang dùng")
        void leastRecentlyUsedDevice_evictedFirst() throws Exception {
            // given — máy 1 đăng nhập đầu tiên nhưng vẫn đang dùng (vừa refresh);
            // máy 2 bỏ không từ lúc đăng nhập
            List<Device> devices = signInDevices(MAX_DEVICES);
            Device earliestButActive = deviceFrom(readJson(
                    refresh(devices.get(0).refreshToken()).andExpect(status().isOk())));

            // when
            signIn();

            // then
            callMe(earliestButActive).andExpect(status().isOk());
            callMe(devices.get(1)).andExpect(status().isForbidden());
        }
    }

    @Nested
    @DisplayName("Đăng xuất và đăng nhập đồng thời")
    class LogoutAndConcurrency {

        @Test
        @DisplayName("Đăng xuất → access token của chính phiên đó hết dùng được ngay")
        void logout_killsAccessTokenOfThatSession() throws Exception {
            Device device = signIn();
            Device other = signIn();

            mvc.perform(post("/api/auth/logout")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("refreshToken", device.refreshToken()))))
                    .andExpect(status().isOk());

            callMe(device)
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value(AccountStatusEnforcementFilter.SESSION_REVOKED_CODE));
            callMe(other).andExpect(status().isOk());
        }

        @Test
        @DisplayName("Hai máy đăng nhập cùng lúc khi còn 1 suất → vẫn đúng 5 phiên sống, không lọt lên 6")
        void concurrentSignIns_neverExceedLimit() throws Exception {
            // given
            signInDevices(MAX_DEVICES - 1);
            ExecutorService pool = Executors.newFixedThreadPool(2);
            CountDownLatch start = new CountDownLatch(1);
            Callable<Device> racingSignIn = () -> {
                start.await();
                return signIn();
            };

            // when
            try {
                Future<Device> first = pool.submit(racingSignIn);
                Future<Device> second = pool.submit(racingSignIn);
                start.countDown();
                first.get();
                second.get();
            } finally {
                pool.shutdownNow();
            }

            // then
            assertThat(activeSessionCount()).isEqualTo(MAX_DEVICES);
        }
    }

    // ───────── helpers ─────────

    /** Một máy đã đăng nhập: cặp token nó đang giữ. */
    private record Device(String accessToken, String refreshToken) {}

    private List<Device> signInDevices(int count) throws Exception {
        List<Device> devices = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            devices.add(signIn());
        }
        return devices;
    }

    private Device signIn() throws Exception {
        return deviceFrom(readJson(mvc.perform(post("/api/auth/login")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("username", USERNAME, "password", PASSWORD))))
                .andExpect(status().isOk())));
    }

    private ResultActions refresh(String refreshToken) throws Exception {
        return mvc.perform(post("/api/auth/refresh")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("refreshToken", refreshToken))));
    }

    private ResultActions callMe(Device device) throws Exception {
        return mvc.perform(get("/api/me").header("Authorization", "Bearer " + device.accessToken()));
    }

    private void registerPush(Device device, String fcmToken) throws Exception {
        mvc.perform(post("/api/devices/register")
                        .header("Authorization", "Bearer " + device.accessToken())
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("token", fcmToken, "platform", "android"))))
                .andExpect(status().isOk());
    }

    private long activeSessionCount() {
        return refreshTokenJpa.findAllByUserIdOrderByCreatedAtAsc(aliceId).stream()
                .filter(session -> !session.isRevoked())
                .count();
    }

    private Device deviceFrom(JsonNode authResponse) {
        return new Device(authResponse.get("token").asText(), authResponse.get("refreshToken").asText());
    }

    private JsonNode readJson(ResultActions result) throws Exception {
        return json.readTree(result.andReturn().getResponse().getContentAsString());
    }
}
