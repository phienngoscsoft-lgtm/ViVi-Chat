package com.example.chat.chat.call;

import com.example.chat.common.UlidCreator;

/**
 * UUID mà iPhone dùng để gọi tên một cuộc gọi với CallKit.
 *
 * <p>CallKit chỉ nhận UUID, còn id cuộc gọi của hệ thống là {@code call_<ULID>}. ULID và
 * UUID cùng là 128 bit nên đổi thẳng được, và app suy ngược lại đúng id gốc mà không cần
 * bảng tra nào — app Flutter cài đúng phép đổi này ở {@code callkit_call_id.dart}; hai
 * bên phải khớp nhau.
 */
final class CallKitUuid {

    private static final String CALL_ID_PREFIX = "call_";

    private CallKitUuid() {}

    /**
     * @throws IllegalArgumentException khi {@code callId} không có dạng {@code call_<ULID>}
     */
    static String fromCallId(String callId) {
        if (callId == null || !callId.startsWith(CALL_ID_PREFIX)) {
            throw new IllegalArgumentException("callId phải có dạng call_<ULID>");
        }
        return UlidCreator.toUuid(callId.substring(CALL_ID_PREFIX.length())).toString();
    }
}
