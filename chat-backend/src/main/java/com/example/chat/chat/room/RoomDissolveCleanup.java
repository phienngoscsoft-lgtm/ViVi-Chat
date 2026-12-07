package com.example.chat.chat.room;

import com.example.chat.chat.appointment.AppointmentRepository;
import com.example.chat.chat.bookmark.MessageBookmarkRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.pin.MessagePinRepository;
import com.example.chat.chat.room.joinrequest.RoomJoinRequestRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import java.time.Instant;

/**
 * Dọn dữ liệu còn sót lại của một nhóm vừa bị giải tán.
 *
 * <p>Xoá mềm hội thoại là đủ để chặn MỌI đường vào nhóm (danh sách hội thoại,
 * lịch sử, tìm kiếm, ghim đều đi qua {@code conversations.deleted_at}). Lớp này
 * lo phần còn lại: những thứ trỏ THẲNG vào nội dung nhóm mà không đi qua hội
 * thoại, nên sẽ sống sót sau khi nhóm biến mất.
 *
 * <p>Ba lối đó, và vì sao mỗi lối phải dọn:
 * <ul>
 *   <li><b>Tin nhắn</b> — hộp thoại xác nhận hứa với người dùng là "xoá tin
 *       nhắn"; xoá mềm để job dọn rác xử lý theo cùng chính sách giữ dữ liệu.</li>
 *   <li><b>Đánh dấu (bookmark)</b> — màn "Tin nhắn quan trọng" đọc theo
 *       messageId, không qua hội thoại.</li>
 *   <li><b>Nhắc hẹn</b> — bộ hẹn giờ quét theo trạng thái nhắc hẹn, nên vẫn đẩy
 *       push "đến giờ hẹn" cho nhóm đã giải tán.</li>
 * </ul>
 * Ghim dọn kèm cho sạch: nó không rò ra ngoài nhóm, nhưng bảng ghim không có
 * khoá ngoại tới tin nhắn nên để lại sẽ thành dòng mồ côi vĩnh viễn.
 *
 * <p>Feature 037 — yêu cầu tham gia đang chờ cũng dọn ở đây (FR-018): khoá ngoại
 * tới {@code conversations} chỉ cascade khi xoá cứng, mà giải tán là xoá mềm.
 */
@Component
public class RoomDissolveCleanup {

    private static final Logger log = LoggerFactory.getLogger(RoomDissolveCleanup.class);

    private final MessageRepository messageRepo;
    private final MessageBookmarkRepository bookmarkRepo;
    private final MessagePinRepository pinRepo;
    private final AppointmentRepository appointmentRepo;
    private final RoomJoinRequestRepository joinRequestRepo;

    public RoomDissolveCleanup(MessageRepository messageRepo,
                               MessageBookmarkRepository bookmarkRepo,
                               MessagePinRepository pinRepo,
                               AppointmentRepository appointmentRepo,
                               RoomJoinRequestRepository joinRequestRepo) {
        this.messageRepo = messageRepo;
        this.bookmarkRepo = bookmarkRepo;
        this.pinRepo = pinRepo;
        this.appointmentRepo = appointmentRepo;
        this.joinRequestRepo = joinRequestRepo;
    }

    /**
     * Chạy trong transaction của {@link RoomService#dissolveRoom} — dọn nửa chừng
     * rồi rollback sẽ để lại nhóm còn sống nhưng tin nhắn đã mất.
     *
     */
    public void purge(String roomId, Instant dissolvedAt) {
        int bookmarks = bookmarkRepo.deleteAllInConversation(roomId);
        int pins = pinRepo.deleteByConversationId(roomId);
        int appointments = appointmentRepo.cancelActiveByConversationId(roomId);
        int joinRequests = joinRequestRepo.deleteAllInConversation(roomId);
        int messages = messageRepo.softDeleteAllInConversation(roomId, dissolvedAt);

        log.info("Giải tán nhóm {} — xoá mềm {} tin, gỡ {} đánh dấu, {} ghim, huỷ {} nhắc hẹn, "
                        + "{} yêu cầu tham gia",
                roomId, messages, bookmarks, pins, appointments, joinRequests);
    }
}
