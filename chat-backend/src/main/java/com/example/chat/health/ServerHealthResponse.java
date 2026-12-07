package com.example.chat.health;

import java.util.Map;

/**
 * Kết quả tự kiểm tra của máy chủ, dành cho ứng dụng khách chẩn đoán sự cố kết nối.
 *
 * <p>Ứng dụng khách dùng chính việc <em>nhận được</em> phản hồi này làm bằng chứng
 * "máy chủ còn sống" — nghĩa là nếu người dùng vẫn không gửi được tin thì nguyên
 * nhân nằm ở thành phần con nào đó ({@code components}), chứ không phải mạng của họ.
 *
 * @param status     UP khi mọi thành phần đều tốt, DEGRADED khi có thành phần hỏng.
 * @param service    Tên dịch vụ, để phân biệt khi có nhiều backend sau proxy.
 * @param serverTime Đồng hồ máy chủ (epoch milli) — lệch giờ lớn cũng là một manh mối.
 * @param components Trạng thái từng thành phần: khoá là tên, giá trị là UP/DOWN.
 */
public record ServerHealthResponse(
        String status,
        String service,
        long serverTime,
        Map<String, String> components
) {
    public static final String UP = "UP";
    public static final String DOWN = "DOWN";
    public static final String DEGRADED = "DEGRADED";

    public static final String COMPONENT_DATABASE = "database";
    public static final String COMPONENT_REALTIME = "realtime";

    public static ServerHealthResponse of(String service, boolean databaseUp, boolean realtimeUp) {
        var components = Map.of(
                COMPONENT_DATABASE, databaseUp ? UP : DOWN,
                COMPONENT_REALTIME, realtimeUp ? UP : DOWN);
        return new ServerHealthResponse(
                databaseUp && realtimeUp ? UP : DEGRADED,
                service,
                System.currentTimeMillis(),
                components);
    }
}
