package com.example.chat.chat.pin;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.time.Instant;
import java.util.List;

public interface MessagePinEventRepository extends JpaRepository<MessagePinEventEntity, String> {

    /**
     * Pin events trong cửa sổ thời gian của một conversation, bắt đầu từ
     * `fromInclusive`. Dùng cho trang đầu của history.
     */
    @Query("""
        select e from MessagePinEventEntity e
        where e.conversationId = :conversationId
          and e.createdAt >= :fromInclusive
        order by e.createdAt asc
        """)
    List<MessagePinEventEntity> findFrom(
            @Param("conversationId") String conversationId,
            @Param("fromInclusive") Instant fromInclusive);

    /**
     * Pin events trong khoảng [fromInclusive, beforeExclusive). Dùng cho các
     * trang paginate `before` của history.
     */
    @Query("""
        select e from MessagePinEventEntity e
        where e.conversationId = :conversationId
          and e.createdAt >= :fromInclusive
          and e.createdAt < :beforeExclusive
        order by e.createdAt asc
        """)
    List<MessagePinEventEntity> findInRange(
            @Param("conversationId") String conversationId,
            @Param("fromInclusive") Instant fromInclusive,
            @Param("beforeExclusive") Instant beforeExclusive);

    /**
     * Xoá trích đoạn nội dung của một tin khỏi MỌI sự kiện ghim/bỏ ghim của nó — dùng
     * khi tin bị thu hồi. Snapshot {@code message_preview} được chụp lúc ghim, nên tin
     * thu hồi rồi vẫn lộ nội dung qua lịch sử ghim và nằm lại trong DB/backup (rà soát
     * DB 2026-09-26). Chuỗi rỗng thì client hiện nhãn dự phòng thay cho trích đoạn.
     */
    @Modifying
    @Query("update MessagePinEventEntity e set e.messagePreview = '' where e.messageId = :messageId")
    int forgetPreviewsOf(@Param("messageId") String messageId);
}
