package com.example.chat.common.outbox;

import java.util.Map;

/**
 * Chiến lược đẩy push notification cho một loại sự kiện outbox.
 *
 * <p>Mỗi feature tự cung cấp handler cho {@code eventType} của mình và đăng ký như một
 * Spring bean; {@link OutboxService} chỉ dispatch theo {@code type} trong payload mà
 * không cần biết chi tiết nghiệp vụ. Nhờ vậy hạ tầng chung {@code common/outbox} không
 * còn phụ thuộc ngược lên các package feature (đảo chiều phụ thuộc — BE-02).
 */
public interface PushNotificationHandler {

    /** True nếu handler này xử lý loại sự kiện {@code eventType} (trường {@code type} của payload). */
    boolean supports(String eventType);

    /**
     * Sinh push notification cho sự kiện. Chạy NGOÀI transaction, sau khi realtime đã
     * publish thành công. Lỗi trong handler không được làm rollback trạng thái event.
     *
     * @param channel kênh Centrifugo đã publish (vd {@code chat:dm:...}, {@code chat:room:...})
     * @param payload payload sự kiện đã giải mã từ JSON
     */
    void handle(String channel, Map<String, Object> payload);
}
