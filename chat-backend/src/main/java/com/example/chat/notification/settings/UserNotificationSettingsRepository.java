package com.example.chat.notification.settings;

import org.springframework.data.jpa.repository.JpaRepository;

public interface UserNotificationSettingsRepository
        extends JpaRepository<UserNotificationSettingsEntity, String> {
}
