package com.example.chat.chat.appointment;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;
import java.time.Instant;
import java.util.List;

@Repository
public interface AppointmentRepository extends JpaRepository<AppointmentEntity, String> {
    List<AppointmentEntity> findByStatusAndAppointmentTimeLessThanEqual(String status, Instant time);

    /** Danh sách nhắc hẹn của 1 hội thoại, loại trạng thái đã huỷ, sớm nhất trước. */
    List<AppointmentEntity> findByConversationIdAndStatusNotOrderByAppointmentTimeAsc(
            String conversationId, String status);

    /**
     * Huỷ mọi nhắc hẹn còn hoạt động của một hội thoại — dùng khi nhóm bị giải tán.
     *
     * <p>Không có bước này, {@code AppointmentScheduler} vẫn đẩy push "đến giờ hẹn"
     * cho các thành viên của một nhóm đã không còn tồn tại: nó quét theo trạng thái
     * nhắc hẹn chứ không theo hội thoại.
     *
     * @return số nhắc hẹn vừa bị huỷ
     */
    @Modifying(clearAutomatically = true, flushAutomatically = true)
    @Query("update AppointmentEntity a set a.status = 'cancelled' "
            + "where a.conversationId = :conversationId and a.status = 'active'")
    int cancelActiveByConversationId(@Param("conversationId") String conversationId);
}
