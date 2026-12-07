package com.example.chat.chat.dm;

public final class ChannelNames {
    private ChannelNames() {}

    /** Tiền tố id conversation thật trong DB — phân biệt với dm-key tổng hợp. */
    private static final String CONVERSATION_ID_PREFIX = "c_";

    /** Khoá ổn định cho cặp 2 user, dùng cho cả `dm_key` lẫn tên channel Centrifugo. */
    public static String dmKey(String userA, String userB) {
        if (userA.compareTo(userB) <= 0) {
            return userA + "_" + userB;
        }
        return userB + "_" + userA;
    }

    /**
     * Nghịch đảo của {@link #dmKey}: tách id phía đối diện ra khỏi một dm-key.
     * Trả null khi [candidate] không phải dm-key của cặp có [userId] — id
     * conversation thật ("c_…") hoặc dm-key của hai người khác.
     *
     * Không tách bằng {@code split("_")} vì bản thân user id đã chứa "_"
     * (tiền tố "u_") nên phải so khớp theo tiền tố / hậu tố.
     */
    public static String peerFromDmKey(String candidate, String userId) {
        if (candidate == null || userId == null
                || candidate.startsWith(CONVERSATION_ID_PREFIX)) {
            return null;
        }
        if (candidate.startsWith(userId + "_")) {
            return candidate.substring(userId.length() + 1);
        }
        if (candidate.endsWith("_" + userId)) {
            return candidate.substring(0, candidate.length() - userId.length() - 1);
        }
        return null;
    }

    public static String dm(String userA, String userB) {
        return "chat:dm:" + dmKey(userA, userB);
    }

    /** Kênh hệ thống riêng cho 1 user — dùng cho event "ngoài luồng DM",
     *  ví dụ typing-from-anywhere để conversations list nhận signal mà
     *  không cần subscribe N kênh typing:dm:*. */
    public static String system(String userId) {
        return "system:" + userId;
    }

    /**
     * Feature 030 — Khoá duy nhất của kho cá nhân, lưu vào cột `dm_key` để mượn
     * ràng buộc UNIQUE sẵn có làm bất biến "mỗi người đúng một kho".
     *
     * Tiền tố "self:" khiến khoá này không bao giờ va với dm-key của một cặp
     * user thật (dạng "<id>_<id>"), nên {@link #peerFromDmKey} vẫn trả null cho nó.
     */
    public static String selfDmKey(String userId) {
        return "self:" + userId;
    }

    /**
     * Feature 030 — Kênh riêng của kho cá nhân.
     *
     * KHÔNG dùng công thức {@link #dm(String, String)} với hai lần cùng một id:
     * nó cho ra "chat:dm:<id>_<id>" hợp lệ về cú pháp nhưng khiến
     * {@link #peerFromDmKey} tách ra chính chủ kho — mọi suy luận "đối phương là
     * ai" phía sau đều sai. Tiền tố riêng làm kênh tự mô tả.
     */
    public static String self(String userId) {
        return "chat:self:" + userId;
    }

    /** Feature 014 — Kênh group chat theo conversationId (varchar 40 prefix "c_"). */
    public static String room(String conversationId) {
        return "chat:room:" + conversationId;
    }

    /** Kênh typing riêng cho nhóm — namespace `typing` (không history/recovery)
     *  nên typing-event không bị replay khi client reconnect, tách khỏi kênh
     *  message `chat:room:*` có history. */
    public static String typingRoom(String conversationId) {
        return "typing:room:" + conversationId;
    }
}
