package com.example.chat.common.logging;

import com.example.chat.common.UlidCreator;
import org.slf4j.MDC;

/**
 * Mã truy vết gắn cho từng request, dùng chung ở ba nơi: dòng access log, header
 * {@code X-Request-Id} trả về client, và trường {@code traceId} trong body lỗi.
 *
 * <p>Nhờ vậy khi người dùng báo lỗi kèm ảnh chụp màn hình là truy ngược được đúng
 * chuỗi log của request đó — thay vì mò theo mốc thời gian.
 *
 * <p>Mã do client gửi lên được chấp nhận để nối liền một thao tác trải trên nhiều
 * request, nhưng phải qua {@link #sanitize} vì đây là dữ liệu không tin cậy: ký tự
 * xuống dòng lọt vào log sẽ dựng được dòng log giả (log injection).
 */
public final class RequestTrace {

    public static final String MDC_KEY = "traceId";
    public static final String HEADER = "X-Request-Id";

    private static final int MAX_LENGTH = 64;

    private RequestTrace() {}

    /** Mở phiên truy vết cho luồng hiện tại; trả về mã đã dùng. */
    public static String begin(String clientSuppliedId) {
        var traceId = sanitize(clientSuppliedId);
        if (traceId == null) {
            traceId = UlidCreator.nextUlid();
        }
        MDC.put(MDC_KEY, traceId);
        return traceId;
    }

    /** Gắn lại mã đã có vào luồng hiện tại (dùng cho vòng async dispatch). */
    public static void resume(String traceId) {
        MDC.put(MDC_KEY, traceId);
    }

    public static void clear() {
        MDC.remove(MDC_KEY);
    }

    /** Mã của request đang xử lý, hoặc {@code null} nếu ngoài phạm vi một request. */
    public static String current() {
        return MDC.get(MDC_KEY);
    }

    /**
     * Giữ lại mã client gửi lên khi nó chỉ gồm chữ, số, {@code -} và {@code _};
     * mọi trường hợp khác trả {@code null} để bên gọi tự sinh mã mới.
     */
    static String sanitize(String candidate) {
        if (candidate == null) {
            return null;
        }
        var trimmed = candidate.trim();
        if (trimmed.isEmpty() || trimmed.length() > MAX_LENGTH) {
            return null;
        }
        for (var i = 0; i < trimmed.length(); i++) {
            if (!isAllowed(trimmed.charAt(i))) {
                return null;
            }
        }
        return trimmed;
    }

    private static boolean isAllowed(char c) {
        return (c >= 'a' && c <= 'z')
                || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9')
                || c == '-'
                || c == '_';
    }
}
