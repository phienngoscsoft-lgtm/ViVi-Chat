package com.example.chat.notification.settings;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

@Entity
@Table(name = "user_notification_settings")
public class UserNotificationSettingsEntity {

    @Id
    @Column(name = "user_id", length = 40)
    private String userId;

    @Column(name = "show_notifications", nullable = false)
    private boolean showNotifications = true;

    @Column(name = "preview_message", nullable = false)
    private boolean previewMessage = true;

    @Column(name = "play_sound", nullable = false)
    private boolean playSound = true;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected UserNotificationSettingsEntity() {}

    public UserNotificationSettingsEntity(String userId, UserNotificationSettings settings, Instant updatedAt) {
        this.userId = userId;
        this.updatedAt = updatedAt;
        apply(settings);
    }

    public void apply(UserNotificationSettings settings) {
        this.showNotifications = settings.showNotifications();
        this.previewMessage = settings.previewMessage();
        this.playSound = settings.playSound();
    }

    public UserNotificationSettings toSettings() {
        return new UserNotificationSettings(showNotifications, previewMessage, playSound);
    }

    public String getUserId() {
        return userId;
    }

    public boolean isShowNotifications() {
        return showNotifications;
    }

    public boolean isPreviewMessage() {
        return previewMessage;
    }

    public boolean isPlaySound() {
        return playSound;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    public void setUpdatedAt(Instant updatedAt) {
        this.updatedAt = updatedAt;
    }
}
