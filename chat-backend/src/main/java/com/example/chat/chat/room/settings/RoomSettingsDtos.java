package com.example.chat.chat.room.settings;

import jakarta.validation.constraints.NotNull;

/**
 * Feature 029 — DTO cho {@code /api/rooms/{roomId}/settings}.
 * Tham chiếu: specs/029-room-permissions/contracts/room-settings-api.yaml.
 */
public final class RoomSettingsDtos {

    private RoomSettingsDtos() {}

    /**
     * Các cờ của một nhóm — dùng cho cả request lẫn response.
     *
     * <p>Ghi là ghi TRỌN BỘ, không cập nhật từng phần: hai quản trị viên sửa cùng
     * lúc thì người ghi sau thắng, và kết quả xác định được trên mọi thiết bị.
     * Vì vậy bảy cờ của 029 đều {@code @NotNull} — thiếu một cờ là 400 chứ không
     * phải "giữ nguyên giá trị cũ".
     *
     * <p><b>Ngoại lệ duy nhất: {@code requireMemberApproval} (037) được vắng mặt</b>,
     * và vắng mặt nghĩa là giữ nguyên (research.md QĐ-3). Bản app trước 037 ghi
     * trọn bộ bảy cờ mà không biết cờ này; bắt buộc thì bản cũ không lưu được gì,
     * còn coi thiếu là {@code false} thì một phó nhóm dùng bản cũ gạt "Ghim tin
     * nhắn" sẽ âm thầm tắt phê duyệt. Response luôn có đủ tám cờ.
     */
    public record RoomSettingsDto(
            @NotNull Boolean allowMemberEditProfile,
            @NotNull Boolean allowMemberPin,
            @NotNull Boolean allowMemberCreateNote,
            @NotNull Boolean allowMemberCreatePoll,
            @NotNull Boolean allowMemberSendMessage,
            @NotNull Boolean highlightAdminMessages,
            @NotNull Boolean allowNewMemberReadHistory,
            Boolean requireMemberApproval) {

        public static RoomSettingsDto from(RoomSettingsEntity entity) {
            return new RoomSettingsDto(
                    entity.isAllowMemberEditProfile(),
                    entity.isAllowMemberPin(),
                    entity.isAllowMemberCreateNote(),
                    entity.isAllowMemberCreatePoll(),
                    entity.isAllowMemberSendMessage(),
                    entity.isHighlightAdminMessages(),
                    entity.isAllowNewMemberReadHistory(),
                    entity.isRequireMemberApproval());
        }
    }
}
