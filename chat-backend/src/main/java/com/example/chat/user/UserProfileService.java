package com.example.chat.user;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Cập nhật hồ sơ cá nhân — của chính mình hoặc do admin sửa hộ.
 *
 * <p>Tồn tại để đổi tên hiển thị luôn kéo theo việc lan tin: mọi đường ghi
 * {@code display_name} phải đi qua đây, nếu không tên mới sẽ nằm im trong CSDL
 * còn máy người dùng vẫn hiện tên cũ.
 */
@Service
public class UserProfileService {

    private final UserRepository userRepository;
    private final DisplayNameChangePropagator displayNameChangePropagator;

    public UserProfileService(UserRepository userRepository,
                              DisplayNameChangePropagator displayNameChangePropagator) {
        this.userRepository = userRepository;
        this.displayNameChangePropagator = displayNameChangePropagator;
    }

    /**
     * Transactional vì việc lan tin có cập nhật hàng loạt tên trong khối trích
     * dẫn — một truy vấn ghi, phải nằm trong giao dịch.
     *
     * @return hồ sơ sau khi cập nhật
     */
    @Transactional
    public User updateProfile(String userId, String displayName,
                              String department, String jobTitle, String workEmail) {
        String previousDisplayName = userRepository.findById(userId)
                .map(User::displayName)
                .orElse(null);

        User updated = userRepository.updateProfile(
                userId, displayName, department, jobTitle, workEmail);

        // Sửa phòng ban / chức danh không đụng gì tới tên, đừng bắt cả hệ thống
        // xử lý một sự kiện rỗng.
        if (!updated.displayName().equals(previousDisplayName)) {
            displayNameChangePropagator.propagate(userId, updated.displayName());
        }
        return updated;
    }
}
