package com.example.chat.chat.conversation;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.util.Collection;
import java.util.List;

@Repository
public interface UserNicknameRepository extends JpaRepository<UserNicknameEntity, UserNicknameEntity.Key> {

    List<UserNicknameEntity> findByIdUserIdAndIdTargetIdIn(String userId, Collection<String> targetIds);

    /**
     * Mọi biệt danh đang trỏ tới một người — tức tất cả những ai KHÔNG nhìn người
     * này bằng tên hiển thị thật. Dùng khi người đó đổi tên, để không gửi tên mới
     * đè lên biệt danh của người khác.
     */
    List<UserNicknameEntity> findByIdTargetId(String targetId);

    /**
     * Mọi tên gợi nhớ MỘT người đang đặt cho người khác. Dùng ở các đường đọc
     * riêng theo người xem (danh sách hội thoại) để dịch lượt nhắc `<@userId>`
     * ra đúng cái tên người đó muốn thấy.
     */
    List<UserNicknameEntity> findByIdUserId(String userId);

}
