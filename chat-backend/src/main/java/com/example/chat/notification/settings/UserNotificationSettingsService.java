package com.example.chat.notification.settings;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Đọc / ghi cài đặt thông báo cấp tài khoản. Người dùng chưa từng đổi cài đặt
 * thì chưa có dòng nào trong DB → trả {@link UserNotificationSettings#DEFAULT}.
 */
@Service
public class UserNotificationSettingsService {

    private final UserNotificationSettingsRepository repository;

    public UserNotificationSettingsService(UserNotificationSettingsRepository repository) {
        this.repository = repository;
    }

    /**
     * Cài đặt hiện hành của một người dùng. Đường push gọi hàm này một lần cho
     * mỗi người nhận (nhóm đông = nhiều lần) — chỉ là tra khoá chính nên chưa
     * cần cache; nếu hồ sơ hiệu năng chỉ ra đây là điểm nóng thì gộp vào truy
     * vấn danh sách thành viên rồi hãy tối ưu.
     */
    @Transactional(readOnly = true)
    public UserNotificationSettings findByUserId(String userId) {
        return repository.findById(userId)
                .map(UserNotificationSettingsEntity::toSettings)
                .orElse(UserNotificationSettings.DEFAULT);
    }

    @Transactional
    public UserNotificationSettings update(String userId, UserNotificationSettings desired) {
        var entity = repository.findById(userId)
                .orElseGet(() -> new UserNotificationSettingsEntity(userId, desired, Instant.now()));
        entity.apply(desired);
        entity.setUpdatedAt(Instant.now());
        return repository.save(entity).toSettings();
    }
}
