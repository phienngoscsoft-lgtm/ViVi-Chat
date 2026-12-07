package com.example.chat.notification;

import com.example.chat.chat.conversation.ConversationSummaryRepository;
import com.example.chat.chat.conversation.UnreadBadgeCounts;
import com.example.chat.notification.settings.UserNotificationSettings;
import com.example.chat.notification.settings.UserNotificationSettingsService;
import com.example.chat.user.AccountStatusCache;
import com.google.firebase.messaging.BatchResponse;
import com.google.firebase.messaging.FirebaseMessagingException;
import com.google.firebase.messaging.MessagingErrorCode;
import com.google.firebase.messaging.SendResponse;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.util.List;
import java.util.Map;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.*;

@DisplayName("PushNotificationService — dọn token FCM chết khỏi DB + khoá gộp push đồng bộ")
class PushNotificationServiceTest {

    private DeviceTokenService deviceTokenService;
    private UserNotificationSettingsService notificationSettingsService;
    private AccountStatusCache accountStatusCache;
    private PushNotificationService service;

    @BeforeEach
    void setUp() {
        deviceTokenService = mock(DeviceTokenService.class);
        notificationSettingsService = mock(UserNotificationSettingsService.class);
        when(notificationSettingsService.findByUserId(any()))
                .thenReturn(UserNotificationSettings.DEFAULT);
        ConversationSummaryRepository conversationSummaryRepo = mock(ConversationSummaryRepository.class);
        when(conversationSummaryRepo.unreadBadgeCountsFor(any(), any()))
                .thenReturn(mock(UnreadBadgeCounts.class));
        accountStatusCache = mock(AccountStatusCache.class);
        when(accountStatusCache.isDeactivated(any())).thenReturn(false);
        // firebaseApp = empty: các test dưới gọi thẳng pruneInvalidTokens nên không chạm Firebase.
        service = new PushNotificationService(
                Optional.empty(), deviceTokenService, conversationSummaryRepo, notificationSettingsService,
                accountStatusCache);
    }

    private SendResponse successResponse() {
        SendResponse response = mock(SendResponse.class);
        when(response.isSuccessful()).thenReturn(true);
        return response;
    }

    private SendResponse failureResponse(MessagingErrorCode errorCode) {
        FirebaseMessagingException exception = mock(FirebaseMessagingException.class);
        when(exception.getMessagingErrorCode()).thenReturn(errorCode);
        SendResponse response = mock(SendResponse.class);
        when(response.isSuccessful()).thenReturn(false);
        when(response.getException()).thenReturn(exception);
        return response;
    }

    private BatchResponse batchOf(SendResponse... responses) {
        BatchResponse batch = mock(BatchResponse.class);
        when(batch.getResponses()).thenReturn(List.of(responses));
        return batch;
    }

    @Nested
    @DisplayName("Người nhận đã bị khoá tài khoản")
    class DeactivatedRecipient {

        private static final String LOCKED_USER_ID = "u_locked";

        @Test
        @DisplayName("Push tin nhắn tới tài khoản bị khoá → không gửi, không đụng tới token")
        void messagePush_toDeactivatedUser_isDropped() {
            when(accountStatusCache.isDeactivated(LOCKED_USER_ID)).thenReturn(true);

            service.sendPushNotification(LOCKED_USER_ID, "Alice", "Chào bạn",
                    Map.of("type", "message"));

            verify(deviceTokenService, never()).getTokensForUser(LOCKED_USER_ID);
        }

        @Test
        @DisplayName("Push cuộc gọi cũng bị chặn — máy bị khoá không nghe máy được")
        void callPush_toDeactivatedUser_isDropped() {
            when(accountStatusCache.isDeactivated(LOCKED_USER_ID)).thenReturn(true);

            service.sendPushNotification(LOCKED_USER_ID, null, null,
                    Map.of("type", "call.incoming"));

            verify(deviceTokenService, never()).getTokensForUser(LOCKED_USER_ID);
        }

        @Test
        @DisplayName("Tài khoản mở khoá lại → push chạy lại, không cần đăng ký token mới")
        void reactivatedUser_receivesPushAgain() {
            when(accountStatusCache.isDeactivated(LOCKED_USER_ID)).thenReturn(false);
            when(deviceTokenService.getTokensForUser(LOCKED_USER_ID)).thenReturn(List.of());

            service.sendPushNotification(LOCKED_USER_ID, "Alice", "Chào bạn",
                    Map.of("type", "message"));

            verify(deviceTokenService, times(1)).getTokensForUser(LOCKED_USER_ID);
        }
    }

    @Nested
    @DisplayName("pruneInvalidTokens — quyết định xoá theo kết quả từng token")
    class PruneInvalidTokens {

        @Test
        @DisplayName("Token bị UNREGISTERED (app gỡ / hết hạn) → xoá đúng token đó khỏi DB")
        void unregisteredToken_isDeleted() {
            // given
            List<String> tokens = List.of("token_chet");
            BatchResponse response = batchOf(failureResponse(MessagingErrorCode.UNREGISTERED));

            // when
            service.pruneInvalidTokens(tokens, response);

            // then
            verify(deviceTokenService, times(1)).deleteInvalidToken("token_chet");
        }

        @Test
        @DisplayName("Token bị SENDER_ID_MISMATCH (thuộc project khác) → xoá khỏi DB")
        void senderIdMismatchToken_isDeleted() {
            // given — đúng lỗi gặp trong sự cố token rác từ project Firebase cũ
            List<String> tokens = List.of("token_project_cu");
            BatchResponse response = batchOf(failureResponse(MessagingErrorCode.SENDER_ID_MISMATCH));

            // when
            service.pruneInvalidTokens(tokens, response);

            // then
            verify(deviceTokenService, times(1)).deleteInvalidToken("token_project_cu");
        }

        @Test
        @DisplayName("Lỗi tạm thời (UNAVAILABLE) → KHÔNG xoá, giữ token để gửi lại sau")
        void transientFailure_keepsToken() {
            // given
            List<String> tokens = List.of("token_con_dung_duoc");
            BatchResponse response = batchOf(failureResponse(MessagingErrorCode.UNAVAILABLE));

            // when
            service.pruneInvalidTokens(tokens, response);

            // then
            verify(deviceTokenService, never()).deleteInvalidToken(any());
        }

        @Test
        @DisplayName("Gửi thành công → KHÔNG xoá token")
        void successfulSend_keepsToken() {
            // given
            List<String> tokens = List.of("token_ok");
            BatchResponse response = batchOf(successResponse());

            // when
            service.pruneInvalidTokens(tokens, response);

            // then
            verify(deviceTokenService, never()).deleteInvalidToken(any());
        }

        @Test
        @DisplayName("Nhiều thiết bị lẫn lộn → chỉ xoá đúng token chết theo vị trí, giữ token thành công và lỗi tạm thời")
        void mixedBatch_deletesOnlyPermanentlyInvalidByIndex() {
            // given — 3 token: [0] gửi OK, [1] chết vĩnh viễn, [2] lỗi tạm thời
            List<String> tokens = List.of("token_ok", "token_chet", "token_tam_loi");
            BatchResponse response = batchOf(
                    successResponse(),
                    failureResponse(MessagingErrorCode.UNREGISTERED),
                    failureResponse(MessagingErrorCode.INTERNAL));

            // when
            service.pruneInvalidTokens(tokens, response);

            // then — chỉ token ở vị trí 1 bị xoá
            verify(deviceTokenService, times(1)).deleteInvalidToken("token_chet");
            verify(deviceTokenService, never()).deleteInvalidToken("token_ok");
            verify(deviceTokenService, never()).deleteInvalidToken("token_tam_loi");
        }
    }

    @Nested
    @DisplayName("unreadData — số tin chưa đọc đính vào data của push (Android tự đọc để đặt số)")
    class UnreadData {

        @Test
        @DisplayName("Tổng 7, hội thoại của push còn 3 tin → data mang cả hai số")
        void conversationHasUnread_carriesTotalAndConversationCount() {
            Map<String, String> data = PushNotificationService.unreadData(7, 3);

            assertThat(data)
                    .containsEntry("badge", "7")
                    .containsEntry("conversationUnread", "3");
        }

        @Test
        @DisplayName("Số của hội thoại bằng 0 (push không gắn hội thoại / đã đọc hết / đang tắt thông báo) → chỉ mang tổng")
        void noConversationUnread_carriesTotalOnly() {
            Map<String, String> data = PushNotificationService.unreadData(7, 0);

            assertThat(data)
                    .containsEntry("badge", "7")
                    .doesNotContainKey("conversationUnread");
        }

        @Test
        @DisplayName("Đã đọc hết mọi thứ → vẫn gửi tổng bằng 0 để máy gỡ số trên icon")
        void nothingUnread_stillCarriesZeroTotal() {
            Map<String, String> data = PushNotificationService.unreadData(0, 0);

            assertThat(data).containsEntry("badge", "0");
        }
    }

    @Nested
    @DisplayName("collapseIdFor — khoá gộp push đồng bộ đọc (nhiều lần đọc chỉ giao bản mới nhất)")
    class CollapseIdFor {

        @Test
        @DisplayName("Push 'read' của một hội thoại → gộp theo đúng hội thoại đó")
        void readPush_collapsesPerConversation() {
            String collapseId = PushNotificationService.collapseIdFor(
                    Map.of("type", "read", "chatId", "u_peer"));

            assertThat(collapseId).isEqualTo("read:u_peer");
        }

        @Test
        @DisplayName("Hai hội thoại khác nhau → khoá gộp khác nhau (không đè thông báo của nhau)")
        void differentConversations_getDifferentCollapseIds() {
            String first = PushNotificationService.collapseIdFor(Map.of("type", "read", "chatId", "u_a"));
            String second = PushNotificationService.collapseIdFor(Map.of("type", "read", "chatId", "u_b"));

            assertThat(first).isNotEqualTo(second);
        }

        @Test
        @DisplayName("Push 'read_all' (không gắn hội thoại) → gộp theo riêng loại push")
        void readAllPush_collapsesByType() {
            assertThat(PushNotificationService.collapseIdFor(Map.of("type", "read_all")))
                    .isEqualTo("read_all");
        }

        @Test
        @DisplayName("Không có type → không gộp (null)")
        void missingType_noCollapse() {
            assertThat(PushNotificationService.collapseIdFor(Map.of("chatId", "u_peer"))).isNull();
        }

        @Test
        @DisplayName("chatId quá dài → cắt về trần 64 ký tự của apns-collapse-id")
        void tooLongId_isTruncatedToApnsLimit() {
            String collapseId = PushNotificationService.collapseIdFor(
                    Map.of("type", "read", "chatId", "u_".repeat(60)));

            assertThat(collapseId).hasSize(64);
        }
    }

    @Nested
    @DisplayName("Cài đặt thông báo của người nhận chi phối push nền")
    class NotificationSettingsGate {

        private static final Map<String, String> MESSAGE_PUSH =
                Map.of("type", "message", "chatId", "u_peer");

        @Test
        @DisplayName("Tắt 'hiển thị thông báo' → bỏ hẳn push tin nhắn, không đụng tới device token")
        void showNotificationsOff_messagePushIsSkipped() {
            // given — người nhận đã tắt hiển thị thông báo trong màn Cài đặt
            when(notificationSettingsService.findByUserId("u_receiver"))
                    .thenReturn(new UserNotificationSettings(false, true, true));

            // when
            service.sendPushNotification("u_receiver", "Alice", "chào bạn", MESSAGE_PUSH);

            // then — chặn trước cả bước đọc token: không gửi và cũng không tốn query
            verify(deviceTokenService, never()).getTokensForUser(any());
        }

        @Test
        @DisplayName("Tắt 'hiển thị thông báo' vẫn KHÔNG chặn push cuộc gọi đến")
        void showNotificationsOff_callPushStillDelivered() {
            when(notificationSettingsService.findByUserId("u_receiver"))
                    .thenReturn(new UserNotificationSettings(false, false, false));

            service.sendPushNotification("u_receiver", null, null, Map.of("type", "call.invite"));

            // then — luồng gửi vẫn chạy tiếp (đọc token của người nhận)
            verify(deviceTokenService, times(1)).getTokensForUser("u_receiver");
        }

        @Test
        @DisplayName("Tắt 'hiển thị thông báo' vẫn KHÔNG chặn push đồng bộ đã đọc")
        void showNotificationsOff_readSyncPushStillDelivered() {
            when(notificationSettingsService.findByUserId("u_receiver"))
                    .thenReturn(new UserNotificationSettings(false, false, false));

            service.sendReadSyncPush("u_receiver", Map.of("type", "read", "chatId", "u_peer"));

            verify(deviceTokenService, times(1)).getTokensForUser("u_receiver");
        }

        @Test
        @DisplayName("Bật đủ 3 công tắc → push tin nhắn đi bình thường")
        void allSettingsOn_messagePushDelivered() {
            service.sendPushNotification("u_receiver", "Alice", "chào bạn", MESSAGE_PUSH);

            verify(deviceTokenService, times(1)).getTokensForUser("u_receiver");
        }
    }

    @Nested
    @DisplayName("decide — áp cài đặt lên nội dung và âm thanh của một push")
    class Decide {

        @Test
        @DisplayName("Tắt 'xem trước nội dung' → thay nội dung tin bằng nhãn trung tính, giữ tiêu đề")
        void previewOff_replacesBodyWithNeutralLabel() {
            var settings = new UserNotificationSettings(true, false, true);

            var decision = PushNotificationService.decide(settings, "message", "chuyển khoản 5 triệu nhé");

            assertThat(decision.suppressed()).isFalse();
            assertThat(decision.body())
                    .as("nội dung thật không được lọt ra màn hình khoá")
                    .isEqualTo("Tin nhắn mới");
        }

        @Test
        @DisplayName("Tắt 'xem trước' với push nhắc hẹn → nhãn riêng của nhắc hẹn")
        void previewOff_appointmentGetsItsOwnLabel() {
            var settings = new UserNotificationSettings(true, false, true);

            var decision = PushNotificationService.decide(settings, "appointment", "Họp giao ban 9h");

            assertThat(decision.body()).isEqualTo("Bạn có một nhắc hẹn");
        }

        @Test
        @DisplayName("Tắt 'phát âm thanh' → đánh dấu push im lặng, nội dung giữ nguyên")
        void soundOff_marksPushAsSilent() {
            var settings = new UserNotificationSettings(true, true, false);

            var decision = PushNotificationService.decide(settings, "message", "chào bạn");

            assertThat(decision.muteSound()).isTrue();
            assertThat(decision.body()).isEqualTo("chào bạn");
        }

        @Test
        @DisplayName("Tắt 'hiển thị thông báo' → suppressed, các cài đặt còn lại không còn ý nghĩa")
        void showOff_suppresses() {
            var settings = new UserNotificationSettings(false, true, true);

            assertThat(PushNotificationService.decide(settings, "message", "chào bạn").suppressed()).isTrue();
        }

        @Test
        @DisplayName("Mặc định (chưa từng đổi cài đặt) → gửi nguyên trạng, có tiếng")
        void defaultSettings_deliverAsIs() {
            var decision = PushNotificationService.decide(
                    UserNotificationSettings.DEFAULT, "message", "chào bạn");

            assertThat(decision.suppressed()).isFalse();
            assertThat(decision.body()).isEqualTo("chào bạn");
            assertThat(decision.muteSound()).isFalse();
        }

        @Test
        @DisplayName("Loại push cuộc gọi / đồng bộ đọc không nằm trong diện bị cài đặt chi phối")
        void callAndReadSyncTypes_areNotSettingsAware() {
            assertThat(PushNotificationService.isSettingsAware("call.invite")).isFalse();
            assertThat(PushNotificationService.isSettingsAware("call.cancel")).isFalse();
            assertThat(PushNotificationService.isSettingsAware("read")).isFalse();
            assertThat(PushNotificationService.isSettingsAware("read_all")).isFalse();
            assertThat(PushNotificationService.isSettingsAware("message")).isTrue();
            assertThat(PushNotificationService.isSettingsAware("appointment")).isTrue();
        }
    }

    @Nested
    @DisplayName("shouldSetMutableContent — bật mutable-content cho iOS khi push có avatarUrl (feature 032)")
    class ShouldSetMutableContent {

        @Test
        @DisplayName("data có avatarUrl → true (cần đánh thức Notification Service Extension)")
        void dataWithAvatarUrl_returnsTrue() {
            assertThat(PushNotificationService.shouldSetMutableContent(
                    Map.of("type", "message", "avatarUrl", "http://cdn/avatars/user/bk1/64.png")))
                    .isTrue();
        }

        @Test
        @DisplayName("data không có avatarUrl → false (giữ hành vi cũ, không đụng iOS extension)")
        void dataWithoutAvatarUrl_returnsFalse() {
            assertThat(PushNotificationService.shouldSetMutableContent(Map.of("type", "message")))
                    .isFalse();
        }

        @Test
        @DisplayName("Push không phải tin nhắn (vd cuộc gọi) không có avatarUrl → false")
        void nonMessagePush_returnsFalse() {
            assertThat(PushNotificationService.shouldSetMutableContent(Map.of("type", "call.invite")))
                    .isFalse();
        }
    }

    @Nested
    @DisplayName("shouldPruneToken — phân loại mã lỗi FCM là 'chết vĩnh viễn' hay 'tạm thời'")
    class ShouldPruneToken {

        @Test
        @DisplayName("UNREGISTERED và SENDER_ID_MISMATCH → xoá (true)")
        void permanentErrors_returnTrue() {
            assertThat(PushNotificationService.shouldPruneToken(MessagingErrorCode.UNREGISTERED)).isTrue();
            assertThat(PushNotificationService.shouldPruneToken(MessagingErrorCode.SENDER_ID_MISMATCH)).isTrue();
        }

        @Test
        @DisplayName("Lỗi tạm thời và null → giữ token (false)")
        void transientOrUnknownErrors_returnFalse() {
            assertThat(PushNotificationService.shouldPruneToken(MessagingErrorCode.UNAVAILABLE)).isFalse();
            assertThat(PushNotificationService.shouldPruneToken(MessagingErrorCode.INTERNAL)).isFalse();
            assertThat(PushNotificationService.shouldPruneToken(MessagingErrorCode.QUOTA_EXCEEDED)).isFalse();
            assertThat(PushNotificationService.shouldPruneToken(null)).isFalse();
        }
    }
}
