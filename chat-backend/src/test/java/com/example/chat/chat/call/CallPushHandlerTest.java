package com.example.chat.chat.call;

import com.example.chat.notification.PushNotificationService;
import com.example.chat.notification.voip.VoipPushService;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import java.time.Instant;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

@DisplayName("CallPushHandler — Đẩy FCM cho sự kiện cuộc gọi (018)")
class CallPushHandlerTest {

    private static final int RING_TIMEOUT_SECONDS = 60;
    private static final CallProperties CALL_PROPERTIES = new CallProperties(RING_TIMEOUT_SECONDS, 8, 30);

    private PushNotificationService pushService;
    private VoipPushService voipPushService;
    private CallPushHandler handler;

    @BeforeEach
    void setUp() {
        pushService = mock(PushNotificationService.class);
        voipPushService = mock(VoipPushService.class);
        handler = new CallPushHandler(pushService, voipPushService, CALL_PROPERTIES);
    }

    @Nested
    @DisplayName("supports")
    class Supports {

        @Test
        @DisplayName("Nhận call.invite và call.ring.stop; từ chối eventType khác")
        void supports_onlyCallEvents() {
            assertThat(handler.supports("call.invite")).isTrue();
            assertThat(handler.supports("call.ring.stop")).isTrue();
            assertThat(handler.supports("message")).isFalse();
            assertThat(handler.supports("call.status")).isFalse();
        }
    }

    @Nested
    @DisplayName("call.invite → push call_invite")
    class Invite {

        private final Map<String, Object> invitePayload = Map.of(
                "type", "call.invite",
                "callId", "call_01ABC",
                "conversationId", "c_123",
                "isRoom", false,
                "mediaType", "audio",
                "initiator", Map.of(
                        "id", "u_caller",
                        "displayName", "An Nguyễn",
                        "avatarUrl", "https://cdn.example/av.webp"),
                "at", 1784275721931L);

        @Test
        @DisplayName("Kênh system:{userId} → gửi data-only đúng người nhận, đủ key theo contract")
        void handle_inviteOnSystemChannel_sendsMinimalDataPush() {
            // FR-001, FR-008 (018): payload tối thiểu, không title/body (data-only)
            handler.handle("system:u_callee", invitePayload);

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushService).sendCallSignalPush(eq("u_callee"), dataCaptor.capture());

            Map<String, String> data = dataCaptor.getValue();
            assertThat(data).containsEntry("type", "call_invite")
                    .containsEntry("callId", "call_01ABC")
                    .containsEntry("conversationId", "c_123")
                    .containsEntry("isRoom", "false")
                    .containsEntry("mediaType", "audio")
                    .containsEntry("callerName", "An Nguyễn")
                    .containsEntry("callerAvatarUrl", "https://cdn.example/av.webp")
                    .containsEntry("at", "1784275721931");
            assertThat(data.keySet())
                    .as("không mang nội dung nào ngoài contract (FR-008)")
                    .containsExactlyInAnyOrder("type", "callId", "conversationId",
                            "isRoom", "mediaType", "callerName", "callerAvatarUrl", "at");
        }

        @Test
        @DisplayName("Người gọi không có avatar → bỏ key callerAvatarUrl (không gửi chuỗi rỗng)")
        void handle_inviteWithoutAvatar_omitsAvatarKey() {
            var payload = new java.util.HashMap<String, Object>(invitePayload);
            payload.put("initiator", Map.of("id", "u_caller", "displayName", "An Nguyễn"));

            handler.handle("system:u_callee", payload);

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushService).sendCallSignalPush(any(), dataCaptor.capture());
            assertThat(dataCaptor.getValue()).doesNotContainKey("callerAvatarUrl");
        }

        @Test
        @DisplayName("Cuộc gọi nhóm → đính conversationName để UI cuộc gọi native hiện tên nhóm")
        void handle_groupCallInvite_includesConversationName() {
            // given — sự kiện của cuộc gọi nhóm mang thêm tên hội thoại
            var payload = new java.util.HashMap<String, Object>(invitePayload);
            payload.put("isRoom", true);
            payload.put("conversationName", "Team Dev");

            // when
            handler.handle("system:u_callee", payload);

            // then — thiết bị chạy nền chỉ có payload này để biết gọi từ nhóm nào
            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushService).sendCallSignalPush(any(), dataCaptor.capture());
            assertThat(dataCaptor.getValue())
                    .containsEntry("isRoom", "true")
                    .containsEntry("conversationName", "Team Dev");
        }

        @Test
        @DisplayName("Cuộc gọi 1-1 → không có key conversationName")
        void handle_directCallInvite_omitsConversationName() {
            handler.handle("system:u_callee", invitePayload);

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushService).sendCallSignalPush(any(), dataCaptor.capture());
            assertThat(dataCaptor.getValue()).doesNotContainKey("conversationName");
        }

        @Test
        @DisplayName("Kênh không phải system: (không xác định người nhận) → bỏ qua, không gửi push")
        void handle_nonSystemChannel_ignored() {
            handler.handle("chat:dm:u_a_u_b", invitePayload);

            verifyNoInteractions(pushService);
            verifyNoInteractions(voipPushService);
        }
    }

    @Nested
    @DisplayName("call.invite → push VoIP cho iPhone")
    class VoipInvite {

        private static final long INVITED_AT_MS = 1784275721931L;

        private final Map<String, Object> invitePayload = Map.of(
                "type", "call.invite",
                "callId", "call_01ARZ3NDEKTSV4RRFFQ69G5FAV",
                "conversationId", "c_123",
                "isRoom", false,
                "mediaType", "video",
                "initiator", Map.of("id", "u_caller", "displayName", "An Nguyễn"),
                "at", INVITED_AT_MS);

        @Test
        @DisplayName("Backend có APNs → gửi push VoIP kèm callUuid, hết hạn đúng lúc hết giờ đổ chuông")
        void handle_inviteWithApnsConfigured_sendsVoipPush() {
            // given
            when(voipPushService.isEnabled()).thenReturn(true);

            // when
            handler.handle("system:u_callee", invitePayload);

            // then
            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> payloadCaptor = ArgumentCaptor.forClass(Map.class);
            ArgumentCaptor<Instant> deadlineCaptor = ArgumentCaptor.forClass(Instant.class);
            verify(voipPushService).sendToUser(eq("u_callee"), payloadCaptor.capture(), deadlineCaptor.capture());

            assertThat(payloadCaptor.getValue())
                    .containsEntry("type", "call_invite")
                    .containsEntry("callId", "call_01ARZ3NDEKTSV4RRFFQ69G5FAV")
                    .containsEntry("mediaType", "video")
                    .containsEntry("callerName", "An Nguyễn")
                    .as("CallKit chỉ nhận UUID nên push VoIP phải mang sẵn UUID của cuộc gọi")
                    .containsEntry("callUuid", "01563e3a-b5d3-d676-4c61-efb99302bd5b");
            assertThat(deadlineCaptor.getValue())
                    .isEqualTo(Instant.ofEpochMilli(INVITED_AT_MS).plusSeconds(RING_TIMEOUT_SECONDS));
        }

        @Test
        @DisplayName("Push FCM vẫn đi song song và KHÔNG mang callUuid (giữ đúng contract 018)")
        void handle_inviteWithApnsConfigured_stillSendsFcmWithoutCallUuid() {
            when(voipPushService.isEnabled()).thenReturn(true);

            handler.handle("system:u_callee", invitePayload);

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushService).sendCallSignalPush(eq("u_callee"), dataCaptor.capture());
            assertThat(dataCaptor.getValue()).doesNotContainKey("callUuid");
        }

        @Test
        @DisplayName("Backend chưa cấu hình APNs → không gửi push VoIP, FCM vẫn đi")
        void handle_inviteWithoutApns_skipsVoipPush() {
            when(voipPushService.isEnabled()).thenReturn(false);

            handler.handle("system:u_callee", invitePayload);

            verify(voipPushService, never()).sendToUser(any(), any(), any());
            verify(pushService).sendCallSignalPush(eq("u_callee"), any());
        }

        @Test
        @DisplayName("callId không đổi được sang UUID → bỏ push VoIP, FCM vẫn đi")
        void handle_inviteWithUnconvertibleCallId_skipsVoipPush() {
            when(voipPushService.isEnabled()).thenReturn(true);
            var payload = new java.util.HashMap<String, Object>(invitePayload);
            payload.put("callId", "call_01ABC");

            handler.handle("system:u_callee", payload);

            verify(voipPushService, never()).sendToUser(any(), any(), any());
            verify(pushService).sendCallSignalPush(eq("u_callee"), any());
        }
    }

    @Nested
    @DisplayName("call.ring.stop → push call_cancel")
    class RingStop {

        @Test
        @DisplayName("Đủ callId + reason để thiết bị đóng UI đúng cuộc gọi (FR-006)")
        void handle_ringStop_sendsCancelPush() {
            handler.handle("system:u_callee", Map.of(
                    "type", "call.ring.stop",
                    "callId", "call_01ABC",
                    "reason", "cancelled"));

            @SuppressWarnings("unchecked")
            ArgumentCaptor<Map<String, String>> dataCaptor = ArgumentCaptor.forClass(Map.class);
            verify(pushService).sendCallSignalPush(eq("u_callee"), dataCaptor.capture());
            assertThat(dataCaptor.getValue())
                    .containsExactlyInAnyOrderEntriesOf(Map.of(
                            "type", "call_cancel",
                            "callId", "call_01ABC",
                            "reason", "cancelled"));
        }

        @Test
        @DisplayName("Hủy chuông KHÔNG đi kênh VoIP — mỗi push VoIP buộc iPhone hiện một cuộc gọi đến")
        void handle_ringStop_neverSendsVoipPush() {
            when(voipPushService.isEnabled()).thenReturn(true);

            handler.handle("system:u_callee", Map.of(
                    "type", "call.ring.stop",
                    "callId", "call_01ABC",
                    "reason", "cancelled"));

            verify(voipPushService, never()).sendToUser(any(), any(), any());
        }

        @Test
        @DisplayName("Mọi reason của 017 (timeout/cancelled/ended/accepted_elsewhere/declined_elsewhere) đều pass-through nguyên vẹn")
        void handle_allRingStopReasons_passedThrough() {
            var reasons = java.util.List.of(
                    "timeout", "cancelled", "ended", "accepted_elsewhere", "declined_elsewhere");
            for (String reason : reasons) {
                var freshService = mock(PushNotificationService.class);
                var freshHandler = new CallPushHandler(freshService, voipPushService, CALL_PROPERTIES);

                freshHandler.handle("system:u_x", Map.of(
                        "type", "call.ring.stop", "callId", "call_1", "reason", reason));

                @SuppressWarnings("unchecked")
                ArgumentCaptor<Map<String, String>> captor = ArgumentCaptor.forClass(Map.class);
                verify(freshService).sendCallSignalPush(any(), captor.capture());
                assertThat(captor.getValue())
                        .as("reason %s phải giữ nguyên", reason)
                        .containsEntry("reason", reason);
            }
        }
    }
}
