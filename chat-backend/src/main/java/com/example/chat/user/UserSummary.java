package com.example.chat.user;

import com.example.chat.avatar.AvatarDto;

/**
 * Trả về cho client trong kết quả tìm kiếm + dùng làm shape "peer info" tối thiểu
 * cho list hội thoại. Không bao giờ chứa password hash hay metadata nhạy cảm.
 */
public record UserSummary(String id, String username, String displayName, AvatarDto avatar) {
    public UserSummary(String id, String username, String displayName) {
        this(id, username, displayName, null);
    }
}

