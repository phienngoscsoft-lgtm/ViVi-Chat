package com.example.chat.user;

import java.util.Map;

/**
 * Body tuỳ chọn của {@code DELETE /api/users/{userId}}.
 *
 * @param successorByRoomId roomId → userId người admin chỉ định nhận quyền trưởng nhóm.
 *                          Nhóm vắng mặt (hoặc body rỗng) thì hệ thống tự chọn theo luật
 *                          mặc định, nên client cũ không truyền gì vẫn chạy như trước.
 */
public record DeactivateUserRequest(Map<String, String> successorByRoomId) {}
