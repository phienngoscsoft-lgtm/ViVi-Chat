package com.example.chat.chat.call.interaction;

import jakarta.persistence.LockModeType;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
import org.springframework.stereotype.Repository;

import java.util.List;
import java.util.Optional;

@Repository
public interface CallPollRepository extends JpaRepository<CallPollEntity, String> {

    /** Toàn bộ poll của một cuộc gọi, cũ → mới (dựng history). */
    List<CallPollEntity> findByCallIdOrderByCreatedAtAsc(String callId);

    /** Poll đang mở của cuộc gọi — kiểm "một poll mở/lúc" (R6) + trả activePoll. */
    Optional<CallPollEntity> findFirstByCallIdAndClosedFalse(String callId);

    /** Mọi poll đang mở — dùng auto-close khi cuộc gọi kết thúc (R4). */
    List<CallPollEntity> findByCallIdAndClosedFalse(String callId);

    /**
     * Đọc poll và KHOÁ dòng tới hết transaction ({@code SELECT … FOR UPDATE}).
     *
     * <p>"Khoá phiếu sau submit" (R3) là kiểm-rồi-chèn: không khoá thì hai lượt bấm
     * gần nhau đều chưa thấy phiếu của nhau và cùng lọt — bình chọn một lựa chọn
     * giữ hai phiếu (rà soát DB 2026-09-26). Lượt đóng poll cũng xếp hàng theo dòng
     * này nên không phiếu nào lọt vào sau khi đóng.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from CallPollEntity p where p.id = :id")
    Optional<CallPollEntity> findByIdForUpdate(@Param("id") String id);
}
