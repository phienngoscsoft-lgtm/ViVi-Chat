package com.example.chat.chat.room;

import com.example.chat.chat.room.settings.RoomSettingsEntity;

import java.util.function.Predicate;

/**
 * Feature 029 — Năm hành động trong nhóm mà quản trị viên bật/tắt được cho thành
 * viên thường. Mỗi hằng biết cờ nào chi phối nó và nói gì khi từ chối (FR-023).
 *
 * <p>Hai cờ còn lại của {@code room_settings} ({@code highlightAdminMessages},
 * {@code allowNewMemberReadHistory}) KHÔNG nằm ở đây: chúng không chặn hành động
 * nào, chỉ đổi cách dữ liệu được đọc và hiển thị.
 */
public enum RoomPermission {

    EDIT_ROOM_PROFILE(
            RoomSettingsEntity::isAllowMemberEditProfile,
            "Chỉ quản trị viên được đổi tên và ảnh nhóm"),

    PIN_CONTENT(
            RoomSettingsEntity::isAllowMemberPin,
            "Chỉ quản trị viên được ghim nội dung trong nhóm này"),

    CREATE_NOTE(
            RoomSettingsEntity::isAllowMemberCreateNote,
            "Chỉ quản trị viên được tạo ghi chú, nhắc hẹn trong nhóm này"),

    CREATE_POLL(
            RoomSettingsEntity::isAllowMemberCreatePoll,
            "Chỉ quản trị viên được tạo bình chọn trong nhóm này"),

    SEND_MESSAGE(
            RoomSettingsEntity::isAllowMemberSendMessage,
            "Nhóm đang khoá, chỉ quản trị viên được gửi tin nhắn");

    /** Mã lỗi chung cho mọi lần từ chối vì cờ tắt — client phân biệt bằng message. */
    public static final String DENIED_ERROR_CODE = "PERMISSION_DENIED";

    private final Predicate<RoomSettingsEntity> allowedForMember;
    private final String deniedMessage;

    RoomPermission(Predicate<RoomSettingsEntity> allowedForMember, String deniedMessage) {
        this.allowedForMember = allowedForMember;
        this.deniedMessage = deniedMessage;
    }

    /** True khi cấu hình hiện tại cho phép thành viên thường làm việc này. */
    public boolean isAllowedForMember(RoomSettingsEntity settings) {
        return allowedForMember.test(settings);
    }

    public String deniedMessage() {
        return deniedMessage;
    }
}
