package com.example.chat.user;

import com.example.chat.chat.conversation.UserNicknameRepository;
import org.springframework.stereotype.Component;

import java.util.Collection;
import java.util.HashMap;
import java.util.Map;

/**
 * Tên mà MỘT người xem muốn thấy khi nhắc tới người khác.
 *
 * <p>Tên gợi nhớ là riêng của từng người xem (bảng {@code user_nicknames} khoá
 * theo cặp người, không theo hội thoại), nên mọi đường đọc trả tên người phải đi
 * qua đây thay vì lấy thẳng {@code display_name} — nếu không, cùng một người sẽ
 * mang hai tên ở hai khung cạnh nhau.
 */
@Component
public class ViewerFacingNames {

    private final UserNicknameRepository nicknameRepo;

    public ViewerFacingNames(UserNicknameRepository nicknameRepo) {
        this.nicknameRepo = nicknameRepo;
    }

    /**
     * Tên gợi nhớ {@code viewerId} đã đặt cho từng người trong {@code targetIds}.
     * Người chưa được đặt tên thì không có mặt trong map — caller lùi về tên
     * hiển thị toàn cục.
     */
    public Map<String, String> forTargets(String viewerId, Collection<String> targetIds) {
        if (targetIds.isEmpty()) return Map.of();
        var result = new HashMap<String, String>();
        for (var nickname : nicknameRepo.findByIdUserIdAndIdTargetIdIn(viewerId, targetIds)) {
            result.put(nickname.getTargetId(), nickname.getNickname());
        }
        return result;
    }

    /** Tên {@code viewerId} muốn thấy cho một người cụ thể trong danh sách đã nạp. */
    public String of(Map<String, String> nicknames, UserEntity user) {
        return nicknames.getOrDefault(user.getId(), user.getDisplayName());
    }
}
