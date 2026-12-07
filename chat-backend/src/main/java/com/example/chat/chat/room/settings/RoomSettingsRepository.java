package com.example.chat.chat.room.settings;

import org.springframework.data.jpa.repository.JpaRepository;

/** Feature 029 — truy cập hàng cấu hình của nhóm; khoá chính là conversationId. */
public interface RoomSettingsRepository extends JpaRepository<RoomSettingsEntity, String> {
}
