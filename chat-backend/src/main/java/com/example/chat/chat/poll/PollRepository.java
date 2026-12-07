package com.example.chat.chat.poll;

import jakarta.persistence.LockModeType;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import java.util.List;
import java.util.Optional;

@Repository
public interface PollRepository extends JpaRepository<PollEntity, String> {

    /**
     * Bình chọn của một hội thoại, mới nhất trước — dùng cho tab "Bình chọn"
     * của Bảng tin hội thoại.
     *
     * Có {@link Limit} vì bảng tin chỉ hiển thị các mục gần đây; hội thoại chạy
     * lâu có thể tích hàng trăm bình chọn mà không ai cuộn tới cuối.
     */
    List<PollEntity> findByConversationIdOrderByCreatedAtDesc(String conversationId, Limit limit);

    /**
     * Đọc bình chọn và KHOÁ dòng tới hết transaction ({@code SELECT … FOR UPDATE}).
     *
     * <p>Bỏ phiếu là "xoá phiếu cũ của người này rồi chèn phiếu mới". Không khoá thì
     * hai lượt bấm gần nhau không thấy phiếu của nhau để xoá, và bình chọn một lựa
     * chọn giữ lại hai phiếu (rà soát DB 2026-09-26, P6). Khoá theo dòng poll nên
     * lượt đóng bình chọn cũng xếp hàng cùng — không có phiếu lọt vào sau khi đóng.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from PollEntity p where p.id = :id")
    Optional<PollEntity> findByIdForUpdate(@Param("id") String id);
}
