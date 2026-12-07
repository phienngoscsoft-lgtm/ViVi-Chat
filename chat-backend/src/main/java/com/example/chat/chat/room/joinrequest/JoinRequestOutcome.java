package com.example.chat.chat.room.joinrequest;

import java.util.Locale;

/**
 * Feature 037 — Lý do một yêu cầu tham gia rời hàng chờ, gửi kèm sự kiện
 * {@code room.join_request.resolved}.
 */
public enum JoinRequestOutcome {

    /** Được duyệt, hoặc được quản trị viên thêm thẳng trong lúc đang chờ. */
    APPROVED,

    /** Bị trưởng/phó nhóm từ chối. */
    REJECTED,

    /** Bị huỷ vì người đó bị chặn khỏi nhóm. */
    CANCELLED;

    /** Giá trị trên dây — chữ thường, khớp contracts/realtime-events.md. */
    public String wireValue() {
        return name().toLowerCase(Locale.ROOT);
    }
}
