package com.example.chat.notification.voip;

import com.example.chat.notification.DeviceTokenService;
import com.example.chat.notification.voip.ApnsVoipClient.Delivery;
import com.example.chat.user.AccountStatusCache;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CompletableFuture;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

@DisplayName("VoipPushService — đẩy push VoIP tới iPhone của người dùng")
class VoipPushServiceTest {

    private static final String RECIPIENT_ID = "u_callee";
    private static final Instant RING_DEADLINE = Instant.ofEpochSecond(1_784_275_781L);
    private static final Map<String, String> INVITE = Map.of("type", "call_invite", "callId", "call_1");

    private final ObjectMapper objectMapper = new ObjectMapper();

    private ApnsVoipClient apnsVoipClient;
    private DeviceTokenService deviceTokenService;
    private AccountStatusCache accountStatusCache;
    private VoipPushService voipPushService;

    @BeforeEach
    void setUp() {
        apnsVoipClient = mock(ApnsVoipClient.class);
        deviceTokenService = mock(DeviceTokenService.class);
        accountStatusCache = mock(AccountStatusCache.class);
        voipPushService = new VoipPushService(apnsVoipClient, deviceTokenService, accountStatusCache, objectMapper);

        when(apnsVoipClient.isEnabled()).thenReturn(true);
        when(apnsVoipClient.send(any(), any(), any()))
                .thenReturn(CompletableFuture.completedFuture(Delivery.DELIVERED));
    }

    @Nested
    @DisplayName("Gửi tới người dùng")
    class SendToUser {

        @Test
        @DisplayName("Người nhận có 2 iPhone → gửi tới cả hai, payload kèm khoá aps rỗng")
        void sendToUser_twoIphones_sendsToEach() throws Exception {
            // given
            when(deviceTokenService.getVoipTokensForUser(RECIPIENT_ID)).thenReturn(List.of("aa11", "bb22"));

            // when
            voipPushService.sendToUser(RECIPIENT_ID, INVITE, RING_DEADLINE);

            // then
            ArgumentCaptor<String> payloadCaptor = ArgumentCaptor.forClass(String.class);
            verify(apnsVoipClient).send(eq("aa11"), payloadCaptor.capture(), eq(RING_DEADLINE));
            verify(apnsVoipClient).send(eq("bb22"), any(), eq(RING_DEADLINE));

            JsonNode payload = objectMapper.readTree(payloadCaptor.getValue());
            assertThat(payload.path("type").asText()).isEqualTo("call_invite");
            assertThat(payload.path("callId").asText()).isEqualTo("call_1");
            assertThat(payload.has("aps")).as("APNs bắt buộc mọi payload có khoá aps").isTrue();
        }

        @Test
        @DisplayName("Người nhận không có iPhone nào → không gọi APNs")
        void sendToUser_noVoipToken_sendsNothing() {
            when(deviceTokenService.getVoipTokensForUser(RECIPIENT_ID)).thenReturn(List.of());

            voipPushService.sendToUser(RECIPIENT_ID, INVITE, RING_DEADLINE);

            verify(apnsVoipClient, never()).send(any(), any(), any());
        }

        @Test
        @DisplayName("Tài khoản người nhận đang bị khoá → không gửi, không tra token")
        void sendToUser_deactivatedAccount_sendsNothing() {
            when(accountStatusCache.isDeactivated(RECIPIENT_ID)).thenReturn(true);

            voipPushService.sendToUser(RECIPIENT_ID, INVITE, RING_DEADLINE);

            verify(deviceTokenService, never()).getVoipTokensForUser(any());
            verify(apnsVoipClient, never()).send(any(), any(), any());
        }

        @Test
        @DisplayName("Backend chưa cấu hình APNs → bỏ qua hoàn toàn")
        void sendToUser_apnsNotConfigured_sendsNothing() {
            when(apnsVoipClient.isEnabled()).thenReturn(false);

            voipPushService.sendToUser(RECIPIENT_ID, INVITE, RING_DEADLINE);

            verify(deviceTokenService, never()).getVoipTokensForUser(any());
            verify(apnsVoipClient, never()).send(any(), any(), any());
        }
    }

    @Nested
    @DisplayName("Dọn token chết")
    class DeadTokens {

        @Test
        @DisplayName("APNs báo token chết → gỡ đúng token đó khỏi DB")
        void sendToUser_tokenInvalid_removesToken() {
            when(deviceTokenService.getVoipTokensForUser(RECIPIENT_ID)).thenReturn(List.of("dead", "alive"));
            when(apnsVoipClient.send(eq("dead"), any(), any()))
                    .thenReturn(CompletableFuture.completedFuture(Delivery.TOKEN_INVALID));

            voipPushService.sendToUser(RECIPIENT_ID, INVITE, RING_DEADLINE);

            verify(deviceTokenService).removeInvalidVoipToken("dead");
            verify(deviceTokenService, never()).removeInvalidVoipToken("alive");
        }

        @Test
        @DisplayName("Lỗi tạm thời → giữ token để lần gọi sau còn đổ chuông")
        void sendToUser_transientFailure_keepsToken() {
            when(deviceTokenService.getVoipTokensForUser(RECIPIENT_ID)).thenReturn(List.of("aa11"));
            when(apnsVoipClient.send(any(), any(), any()))
                    .thenReturn(CompletableFuture.completedFuture(Delivery.FAILED));

            voipPushService.sendToUser(RECIPIENT_ID, INVITE, RING_DEADLINE);

            verify(deviceTokenService, never()).removeInvalidVoipToken(any());
        }
    }
}
