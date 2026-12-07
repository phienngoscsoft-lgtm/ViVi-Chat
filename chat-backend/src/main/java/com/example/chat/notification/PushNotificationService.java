package com.example.chat.notification;

import com.example.chat.chat.conversation.ConversationSummaryRepository;
import com.example.chat.chat.conversation.UnreadBadgeCounts;
import com.example.chat.notification.settings.UserNotificationSettings;
import com.example.chat.notification.settings.UserNotificationSettingsService;
import com.example.chat.user.AccountStatusCache;
import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.AndroidConfig;
import com.google.firebase.messaging.ApnsConfig;
import com.google.firebase.messaging.Aps;
import com.google.firebase.messaging.BatchResponse;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.FirebaseMessagingException;
import com.google.firebase.messaging.MessagingErrorCode;
import com.google.firebase.messaging.MulticastMessage;
import com.google.firebase.messaging.SendResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import java.time.Duration;
import java.util.List;
import java.util.Map;

@Service
public class PushNotificationService {

    private static final Logger log = LoggerFactory.getLogger(PushNotificationService.class);

    /**
     * Tiền tố gắn trước tiêu đề push của hội thoại nhóm để người nhận phân biệt
     * nhanh với tin nhắn 1-1. Phải khớp dấu hiệu nhóm mà frontend hiển thị cho
     * thông báo realtime (xem {@code global_chat_listener.dart}).
     */
    public static final String GROUP_TITLE_BADGE = "👥 ";

    /**
     * Trạng thái đã đọc cũ hơn ngần này không còn đáng đánh thức máy: khi mở lại app
     * client tự đối chiếu {@code /api/conversations/unread-sync} rồi gỡ thông báo tồn
     * đọng, nên push quá hạn chỉ tốn pin mà không thêm thông tin gì.
     */
    private static final Duration SILENT_SYNC_TTL = Duration.ofMinutes(10);

    /** Độ ưu tiên APNs cho push không hiển thị (5 = tiết kiệm năng lượng, Apple yêu cầu cho silent push). */
    private static final String APNS_PRIORITY_BACKGROUND = "5";

    /** Trần độ dài của {@code apns-collapse-id} theo đặc tả APNs. */
    private static final int APNS_COLLAPSE_ID_MAX_LENGTH = 64;

    /**
     * Chuông tin nhắn riêng của app trên iOS. Phải trùng tên file mà app chép sang
     * {@code Library/Sounds} lúc khởi động (hằng {@code iosMessageSoundFileName} phía
     * Flutter) — iOS chỉ tìm chuông ở đó hoặc trong bundle app.
     *
     * <p>Bản app cũ chưa có file này vẫn an toàn: thiếu file thì iOS tự lùi về chuông
     * mặc định, thông báo không bị mất.
     */
    private static final String APNS_MESSAGE_SOUND = "message_notification.wav";

    /**
     * Loại push chịu ảnh hưởng của cài đặt thông báo người dùng, kèm nội dung thay thế
     * khi người nhận tắt "xem trước nội dung".
     *
     * <p>Cố tình là whitelist chứ không phải blacklist: push cuộc gọi ({@code call.*})
     * và push đồng bộ đọc ({@code read}, {@code read_all}) phải luôn tới nơi — cuộc gọi
     * nhỡ vì người dùng từng tắt thông báo tin nhắn là hỏng nghiệp vụ. Loại push thêm về
     * sau cũng mặc định KHÔNG bị chặn cho tới khi được ghi tên vào đây.
     */
    private static final Map<String, String> HIDDEN_BODY_BY_TYPE = Map.of(
            "message", "Tin nhắn mới",
            "appointment", "Bạn có một nhắc hẹn");

    /**
     * Cờ báo client vẽ thông báo trên kênh im lặng (người nhận đã tắt "phát âm thanh").
     * Android nhận push data-only rồi tự vẽ local notification nên âm thanh do CHANNEL
     * phía app quyết định, backend không tắt được từ xa — chỉ báo hiệu qua data.
     */
    static final String SILENT_DATA_KEY = "silent";

    /**
     * Khoá data chứa id hội thoại mà push nói tới. Push nào có khoá này thì được đính
     * thêm số chưa đọc của riêng hội thoại đó; app chỉ dùng số ấy cho thông báo tin nhắn.
     */
    public static final String CONVERSATION_ID_DATA_KEY = "conversationId";

    static final String BADGE_DATA_KEY = "badge";
    static final String CONVERSATION_UNREAD_DATA_KEY = "conversationUnread";

    /**
     * Cách chuyển phát một push. Khác nhau ở chỗ có đánh thức app ở nền hay không,
     * nên không suy ngầm từ việc "title có null hay không" — push cuộc gọi cũng
     * không có title nhưng phải đi đường ưu tiên cao như push hiển thị.
     */
    private enum Delivery {
        /** Người dùng thấy được: ưu tiên cao, không TTL. */
        ALERT,
        /**
         * Tín hiệu cuộc gọi (mời / hủy chuông): không hiển thị gì nhưng phải tới ngay để app
         * tự đổ hoặc tắt chuông. Android đi ưu tiên cao như {@link #ALERT}; iOS phải có
         * {@code content-available}, nếu không app đang chạy nền không hề được gọi dậy.
         */
        CALL_SIGNAL,
        /** Đồng bộ trạng thái giữa các thiết bị, người dùng không thấy: ưu tiên thấp, gộp được, TTL ngắn. */
        SILENT_SYNC
    }

    private final FirebaseApp firebaseApp;
    private final DeviceTokenService deviceTokenService;
    private final ConversationSummaryRepository conversationSummaryRepository;
    private final UserNotificationSettingsService notificationSettingsService;
    private final AccountStatusCache accountStatusCache;

    public PushNotificationService(java.util.Optional<FirebaseApp> firebaseApp,
                                   DeviceTokenService deviceTokenService,
                                   ConversationSummaryRepository conversationSummaryRepository,
                                   UserNotificationSettingsService notificationSettingsService,
                                   AccountStatusCache accountStatusCache) {
        this.firebaseApp = firebaseApp.orElse(null);
        this.deviceTokenService = deviceTokenService;
        this.conversationSummaryRepository = conversationSummaryRepository;
        this.notificationSettingsService = notificationSettingsService;
        this.accountStatusCache = accountStatusCache;
    }

    public void sendPushNotification(String recipientId, String title, String body, Map<String, String> data) {
        send(recipientId, title, body, data, Delivery.ALERT);
    }

    /**
     * Push báo app tự đổ chuông hoặc tắt chuông cuộc gọi. Không chịu cài đặt thông báo của
     * người nhận: tắt thông báo tin nhắn không có nghĩa là muốn nhỡ cuộc gọi.
     *
     * <p>Riêng iPhone, push này chỉ tới được app còn đang chạy. App đã tắt hẳn thì phải
     * nhờ push VoIP ({@code VoipPushService}).
     */
    public void sendCallSignalPush(String recipientId, Map<String, String> data) {
        send(recipientId, null, null, data, Delivery.CALL_SIGNAL);
    }

    /**
     * Push không hiển thị, chỉ để các thiết bị KHÁC của chính người đọc dọn thông báo và
     * cập nhật badge (RT-01). Trên iOS phải có {@code content-available} thì app ở nền mới
     * được đánh thức để gỡ thông báo; trên Android app luôn nhận được vì đây là data-only.
     */
    public void sendReadSyncPush(String recipientId, Map<String, String> data) {
        send(recipientId, null, null, data, Delivery.SILENT_SYNC);
    }

    /**
     * Push "đã có bản mới" tới đúng những máy đang chạy bản cũ.
     *
     * <p>Khác mọi push khác ở chỗ nhắm theo THIẾT BỊ chứ không theo người: một người
     * có thể vừa có iPhone đã cập nhật vừa có Android còn cũ, và chỉ máy cũ mới cần
     * biết. Cũng vì vậy không tính badge (đây không phải tin nhắn chưa đọc) và không
     * soi cài đặt thông báo tin nhắn — người tắt xem trước nội dung tin nhắn vẫn cần
     * biết app của họ đã hết hỗ trợ.
     */
    public void sendDeviceBroadcast(List<String> registrationTokens, String title, String body,
                                    Map<String, String> data) {
        if (registrationTokens.isEmpty()) return;

        Map<String, String> payload = new java.util.HashMap<>(data);
        payload.put("title", title);
        payload.put("body", body);

        if (firebaseApp == null) {
            log.info("[MOCK PUSH] Firebase ở chế độ giả lập — bỏ broadcast tới {} thiết bị, type={}",
                    registrationTokens.size(), data.get("type"));
            return;
        }

        try {
            MulticastMessage message = MulticastMessage.builder()
                    .addAllTokens(registrationTokens)
                    .setAndroidConfig(androidConfigFor(Delivery.ALERT, data))
                    .setApnsConfig(apnsConfigFor(Delivery.ALERT, title, body, 0, false, data))
                    .putAllData(payload)
                    .build();
            BatchResponse response = FirebaseMessaging.getInstance(firebaseApp)
                    .sendEachForMulticastAsync(message).get();

            log.info("Đã broadcast push type={} tới {} thiết bị, successCount={}, failureCount={}",
                    data.get("type"), registrationTokens.size(),
                    response.getSuccessCount(), response.getFailureCount());

            if (response.getFailureCount() > 0) {
                pruneInvalidTokens(registrationTokens, response);
            }
        } catch (Exception e) {
            log.error("Broadcast push type={} thất bại: {}", data.get("type"), e.getMessage(), e);
        }
    }

    private void send(String recipientId, String title, String body, Map<String, String> data, Delivery delivery) {
        // Tài khoản bị khoá không mở được app, nên mọi push tới họ chỉ còn là phiền
        // nhiễu — và với push tin nhắn thì còn là rò nội dung ra một tài khoản đã bị
        // cắt quyền. Hỏi trạng thái (đã cache) trước cả cài đặt thông báo vì đây là
        // điều kiện cứng, không phải tuỳ chọn của người dùng. Khoá tài khoản giờ còn
        // gỡ luôn token các máy (SessionRevoker), nên đây chỉ là lớp chặn dự phòng.
        if (accountStatusCache.isDeactivated(recipientId)) {
            log.info("userId={} đang bị khoá — bỏ push type={}", recipientId, data.get("type"));
            return;
        }

        // Cài đặt của người NHẬN quyết định push này còn được gửi không và gửi ở dạng nào.
        // Đặt trước mọi truy vấn khác để người đã tắt thông báo không tốn query token/unread.
        String type = data.get("type");
        Decision decision = isSettingsAware(type)
                ? decide(notificationSettingsService.findByUserId(recipientId), type, body)
                : Decision.deliverAsIs(body);
        if (decision.suppressed()) {
            log.debug("userId={} đã tắt hiển thị thông báo → bỏ push type={}", recipientId, type);
            return;
        }
        String effectiveBody = decision.body();
        boolean muteSound = decision.muteSound();

        List<DeviceTokenEntity> tokens = deviceTokenService.getTokensForUser(recipientId);
        if (tokens.isEmpty()) {
            // INFO chứ không DEBUG: prod chạy ở mức INFO, mà đây là ranh giới quan trọng
            // nhất khi truy "vì sao máy không đổ chuông / không có thông báo" — phân biệt
            // "backend không có token nào của máy" với "đã đẩy sang FCM rồi". Chỉ userId
            // và loại push, không có nội dung (SEC-06).
            log.info("Không có device token cho userId={} — bỏ push type={}", recipientId, type);
            return;
        }

        List<String> registrationTokens = tokens.stream()
                .map(DeviceTokenEntity::getToken)
                .toList();

        // Số tin chưa đọc của người nhận: tổng để đặt Badge, và riêng hội thoại mà push
        // nói tới để gắn vào thông báo của nó.
        // PERF-02: một query trả thẳng hai con số, thay vì kéo về hai danh sách hội thoại
        // đầy đủ (tới 200 dòng mỗi cái, kèm tin nhắn cuối/avatar) rồi cộng tay.
        int totalUnread = 0;
        int conversationUnread = 0;
        try {
            UnreadBadgeCounts unread = conversationSummaryRepository.unreadBadgeCountsFor(
                    recipientId, data.get(CONVERSATION_ID_DATA_KEY));
            totalUnread = unread.getTotal();
            conversationUnread = unread.getInConversation();
        } catch (Exception e) {
            log.error("Failed to calculate unread counts for recipientId={}: {}", recipientId, e.getMessage());
        }

        Map<String, String> mutableData = new java.util.HashMap<>(data);
        mutableData.putAll(unreadData(totalUnread, conversationUnread));
        if (title != null) {
            mutableData.put("title", title);
        }
        if (effectiveBody != null) {
            mutableData.put("body", effectiveBody);
        }
        if (muteSound) {
            mutableData.put(SILENT_DATA_KEY, "true");
        }

        if (firebaseApp == null) {
            // Không log title/body/data: đó là nội dung tin nhắn (PII). Chỉ log
            // metadata đủ để debug luồng gửi (SEC-06). Muốn xem nội dung khi dev
            // thì bật TRACE riêng cho class này.
            log.info("[MOCK PUSH] Firebase is in Mock Mode. Gửi thông báo đến userId={} ({} thiết bị), badge={}",
                    recipientId, registrationTokens.size(), totalUnread);
            log.trace("[MOCK PUSH] userId={} tiêu đề={} nội dung={} data={}",
                    recipientId, title, effectiveBody, mutableData);
            return;
        }

        try {
            // Không set top-level Notification: trên Android nó sẽ khiến OS tự hiển thị
            // (gây nhân đôi thông báo với local notification do app vẽ). iOS vẫn hiển thị
            // qua APNs alert trong Aps, và Dart background handler không chạy cho push
            // hiển thị (không có content-available) nên iOS chỉ hiện đúng một thông báo.
            MulticastMessage message = MulticastMessage.builder()
                    .addAllTokens(registrationTokens)
                    .setAndroidConfig(androidConfigFor(delivery, data))
                    .setApnsConfig(apnsConfigFor(delivery, title, effectiveBody, totalUnread, muteSound, data))
                    .putAllData(mutableData)
                    .build();
            BatchResponse response = FirebaseMessaging.getInstance(firebaseApp).sendEachForMulticastAsync(message).get();

            log.info("Sent push notification to userId={} on {} devices, successCount={}, failureCount={}, delivery={}, badge={}",
                    recipientId, registrationTokens.size(), response.getSuccessCount(), response.getFailureCount(), delivery, totalUnread);

            if (response.getFailureCount() > 0) {
                pruneInvalidTokens(registrationTokens, response);
            }
        } catch (Exception e) {
            log.error("Failed to send push notification to userId={}: {}", recipientId, e.getMessage(), e);
        }
    }

    /**
     * Phần data mang số tin chưa đọc. iOS đọc tổng từ {@code aps.badge}; Android không có
     * khái niệm tương đương nên app tự đọc cả hai số ở đây: tổng để đặt lên icon, số của
     * hội thoại để gắn vào thông báo của hội thoại đó.
     *
     * <p>Số của hội thoại vắng mặt khi bằng 0 — push không gắn với hội thoại nào, hội
     * thoại đã đọc hết, hoặc đang tắt thông báo (push nhắc tên): app khi đó để thông báo
     * tự tính là một mục.
     */
    static Map<String, String> unreadData(int totalUnread, int conversationUnread) {
        Map<String, String> unread = new java.util.HashMap<>();
        unread.put(BADGE_DATA_KEY, String.valueOf(totalUnread));
        if (conversationUnread > 0) {
            unread.put(CONVERSATION_UNREAD_DATA_KEY, String.valueOf(conversationUnread));
        }
        return unread;
    }

    /**
     * Kết quả soi cài đặt thông báo của người nhận cho một push cụ thể.
     *
     * @param suppressed không gửi nữa (người nhận đã tắt hiển thị thông báo)
     * @param body       nội dung sau khi áp cài đặt "xem trước nội dung"
     * @param muteSound  người nhận đã tắt âm thanh → thông báo phải im lặng
     */
    record Decision(boolean suppressed, String body, boolean muteSound) {

        static Decision deliverAsIs(String body) {
            return new Decision(false, body, false);
        }
    }

    /** Loại push này có bị cài đặt thông báo của người dùng chi phối không. */
    static boolean isSettingsAware(String type) {
        return HIDDEN_BODY_BY_TYPE.containsKey(type);
    }

    /**
     * Áp cài đặt của người nhận lên một push {@link #isSettingsAware(String) chịu chi phối}.
     * Tách riêng khỏi {@link #send} vì đây là toàn bộ phần nghiệp vụ đáng test, còn phần
     * còn lại chỉ là dựng payload FCM.
     */
    static Decision decide(UserNotificationSettings settings, String type, String body) {
        if (!settings.showNotifications()) {
            return new Decision(true, body, false);
        }
        String effectiveBody = settings.previewMessage() ? body : HIDDEN_BODY_BY_TYPE.get(type);
        return new Decision(false, effectiveBody, !settings.playSound());
    }

    /**
     * Android luôn gửi DATA-ONLY (không đính notification block). Nếu đính notification
     * block, HỆ ĐIỀU HÀNH sẽ tự hiển thị một thông báo TRONG KHI background handler của
     * app cũng vẽ một local notification nữa → người nhận thấy 2 thông báo cho cùng 1 tin.
     * App tự quản lý việc hiển thị (vẽ theo chatId để còn gỡ khi đã đọc, đặt badge, dedup
     * với realtime) nên chỉ để app vẽ đúng một thông báo.
     */
    private static AndroidConfig androidConfigFor(Delivery delivery, Map<String, String> data) {
        if (delivery != Delivery.SILENT_SYNC) {
            return AndroidConfig.builder()
                    .setPriority(AndroidConfig.Priority.HIGH)
                    .build();
        }
        AndroidConfig.Builder builder = AndroidConfig.builder()
                .setPriority(AndroidConfig.Priority.NORMAL)
                .setTtl(SILENT_SYNC_TTL.toMillis());
        String collapseId = collapseIdFor(data);
        if (collapseId != null) {
            builder.setCollapseKey(collapseId);
        }
        return builder.build();
    }

    private static ApnsConfig apnsConfigFor(Delivery delivery, String title, String body,
                                            int badge, boolean muteSound, Map<String, String> data) {
        Aps.Builder apsBuilder = Aps.builder().setBadge(badge);
        if (title != null && body != null) {
            apsBuilder.setAlert(com.google.firebase.messaging.ApsAlert.builder()
                    .setTitle(title)
                    .setBody(body)
                    .build());
            // Khác Android (app tự vẽ nên tự chọn kênh), iOS hiển thị thẳng từ APNs:
            // bỏ hẳn sound là cách duy nhất để thông báo im lặng.
            if (!muteSound) {
                apsBuilder.setSound(APNS_MESSAGE_SOUND);
            }
        }
        if (shouldSetMutableContent(data)) {
            // mutable-content cho phép Notification Service Extension (iOS, feature 032)
            // chạy trước khi hiển thị để tải avatarUrl và đính vào thông báo dưới dạng
            // UNNotificationAttachment — không có cờ này thì extension không được gọi.
            apsBuilder.setMutableContent(true);
        }

        ApnsConfig.Builder builder = ApnsConfig.builder();
        if (delivery != Delivery.ALERT) {
            // content-available là điều kiện BẮT BUỘC để iOS đánh thức app ở nền; thiếu nó
            // thì push chỉ cập nhật badge: thông báo cũ vẫn nằm lại ở Notification Center,
            // và chuông cuộc gọi không tắt khi người gọi đã cúp. Apple chỉ nhận loại push
            // này ở mức ưu tiên 5.
            apsBuilder.setContentAvailable(true);
            builder.putHeader("apns-priority", APNS_PRIORITY_BACKGROUND);
        }
        if (delivery == Delivery.SILENT_SYNC) {
            String collapseId = collapseIdFor(data);
            if (collapseId != null) {
                builder.putHeader("apns-collapse-id", collapseId);
            }
        }
        return builder.setAps(apsBuilder.build()).build();
    }

    /**
     * Push có avatarUrl (feature 032) thì cần {@code mutable-content} để iOS chạy
     * Notification Service Extension trước khi hiển thị — tách hàm thuần để test trực
     * tiếp, vì {@link ApnsConfig}/{@link Aps} của Firebase SDK không lộ getter public
     * để kiểm tra ngược giá trị đã build.
     */
    static boolean shouldSetMutableContent(Map<String, String> data) {
        return data.get("avatarUrl") != null;
    }

    /**
     * Khoá gộp cho push đồng bộ đọc: nhiều lần đọc cùng một hội thoại khi máy đang ngủ chỉ
     * cần giao bản mới nhất. {@code null} = không gộp.
     *
     * <p>Lưu ý FCM chỉ giữ TỐI ĐA 4 collapse key khác nhau cho mỗi thiết bị: đọc liên tiếp
     * nhiều hội thoại lúc máy offline thì một số push đồng bộ sẽ bị bỏ. Chấp nhận được vì
     * client còn đối chiếu {@code /api/conversations/unread-sync} khi mở lại app và dọn nốt
     * thông báo tồn đọng — nếu bỏ bước đối chiếu đó thì phải bỏ luôn collapse ở đây.
     */
    static String collapseIdFor(Map<String, String> data) {
        String type = data.get("type");
        if (type == null) {
            return null;
        }
        String chatId = data.get("chatId");
        String collapseId = chatId != null ? type + ":" + chatId : type;
        return collapseId.length() <= APNS_COLLAPSE_ID_MAX_LENGTH
                ? collapseId
                : collapseId.substring(0, APNS_COLLAPSE_ID_MAX_LENGTH);
    }

    /**
     * Dọn khỏi DB những token bị FCM từ chối vĩnh viễn (self-healing). Kết quả
     * multicast trả về cùng thứ tự với {@code registrationTokens} nên map response
     * thứ {@code i} về đúng token thứ {@code i}. Chỉ xoá khi lỗi là vĩnh viễn
     * (xem {@link #shouldPruneToken}); lỗi tạm thời (mạng, quota) giữ token lại để
     * không mất token còn dùng được.
     */
    void pruneInvalidTokens(List<String> registrationTokens, BatchResponse response) {
        List<SendResponse> responses = response.getResponses();
        for (int i = 0; i < responses.size(); i++) {
            SendResponse sendResponse = responses.get(i);
            if (sendResponse.isSuccessful()) {
                continue;
            }
            FirebaseMessagingException exception = sendResponse.getException();
            MessagingErrorCode errorCode = exception != null ? exception.getMessagingErrorCode() : null;
            if (shouldPruneToken(errorCode)) {
                deviceTokenService.deleteInvalidToken(registrationTokens.get(i));
            } else {
                // Chỉ log errorCode (không log message — có thể chứa chi tiết nhạy cảm).
                log.warn("FCM gửi lỗi nhưng giữ lại token (lỗi tạm thời): errorCode={}", errorCode);
            }
        }
    }

    /**
     * Token có nên bị xoá khỏi DB không, dựa trên mã lỗi FCM. Chỉ xoá với các lỗi
     * "token chết" vĩnh viễn — gửi lại chắc chắn vẫn hỏng: {@code UNREGISTERED}
     * (app gỡ / token hết hạn) và {@code SENDER_ID_MISMATCH} (token thuộc Firebase
     * project khác). Các lỗi còn lại (UNAVAILABLE, INTERNAL, QUOTA_EXCEEDED...) là
     * tạm thời nên giữ token.
     */
    static boolean shouldPruneToken(MessagingErrorCode errorCode) {
        return errorCode == MessagingErrorCode.UNREGISTERED
                || errorCode == MessagingErrorCode.SENDER_ID_MISMATCH;
    }
}
