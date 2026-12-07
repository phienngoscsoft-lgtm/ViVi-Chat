package com.example.chat.chat.room.settings;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import org.springframework.stereotype.Component;

import java.time.Instant;

/**
 * Feature 029 — Mốc thời gian sớm nhất mà một người được nhìn thấy nội dung của
 * một hội thoại, khi cờ {@code allowNewMemberReadHistory} bị tắt (FR-020).
 *
 * <p>Đây là <b>một</b> luật dùng chung cho cả bảy lối đọc (hàng tin, nhảy tới
 * tin, tìm kiếm, bản xem trước ở danh sách hội thoại, danh sách ghim, trích dẫn
 * trả lời, danh sách ghi chú/bình chọn/nhắc hẹn). Bảy bản sao của cùng một luật
 * sẽ trôi khác nhau theo thời gian — đúng kiểu hỏng mà FR-020 sinh ra để chặn.
 *
 * <p>Mốc này <b>không</b> thay thế {@code history_cleared_at} ("xoá lịch sử phía
 * tôi") mà cộng hưởng với nó: truy vấn lấy mốc muộn hơn trong hai cái. Vì vậy
 * {@link #visibleFrom} chỉ tính phần mốc-tham-gia, phần còn lại vẫn nằm trong SQL
 * sẵn có; lối đọc nào không có sẵn SQL đó thì dùng
 * {@link #visibleFromIncludingClearedHistory}.
 *
 * <p>Giới hạn được đánh giá tại <b>thời điểm đọc</b>, không đóng băng lúc tham
 * gia: bật lại cờ là thành viên mới đọc được toàn bộ lịch sử ngay (FR-019).
 */
@Component
public class RoomHistoryVisibility {

    /**
     * Cùng luật {@link #visibleFrom} viết bằng SQL, cho truy vấn trả tin của NHIỀU
     * hội thoại một lúc (danh sách hội thoại, tìm kiếm toàn cục) — ở đó không có một
     * mốc chung nào tính sẵn ở Java được. Giữ một bản duy nhất ở đây để các truy vấn
     * đó không trôi khác nhau.
     *
     * <p>Yêu cầu alias: {@code m} (messages), {@code c} (conversations), {@code me}
     * (dòng conversation_members của người xem). Thiếu hàng room_settings ⇒ coalesce
     * true, đúng mặc định của {@link RoomSettingsEntity}. KHÔNG gồm
     * {@code history_cleared_at} — truy vấn tự thêm vế đó, như {@link #visibleFrom}.
     */
    public static final String SQL_READABLE_UNDER_JOIN_CUTOFF = """
            (c.type <> 'room'
             or m.created_at > me.joined_at
             or coalesce((select rs.allow_new_member_read_history
                          from room_settings rs
                          where rs.conversation_id = m.conversation_id), true))""";

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final RoomSettingsReader settingsReader;

    public RoomHistoryVisibility(ConversationRepository conversationRepo,
                                 ConversationMemberRepository memberRepo,
                                 RoomSettingsReader settingsReader) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.settingsReader = settingsReader;
    }

    /**
     * Mốc chặn cho {@code viewerId} trong {@code conversationId}, hoặc {@code null}
     * khi không có giới hạn nào (DM, kho cá nhân, hoặc cờ đang bật).
     *
     * <p>Người rời nhóm rồi vào lại đã được ghi {@code joined_at} mới, nên họ chỉ
     * thấy từ lần tham gia gần nhất — thoả US4 kịch bản 4 mà không cần xử lý riêng.
     */
    public Instant visibleFrom(String viewerId, String conversationId) {
        var conversation = conversationRepo.findById(conversationId).orElse(null);
        if (conversation == null || !conversation.isRoom()) {
            return null;
        }
        if (settingsReader.read(conversationId).isAllowNewMemberReadHistory()) {
            return null;
        }
        return memberRepo.findById(new ConversationMemberEntity.Key(conversationId, viewerId))
                .map(ConversationMemberEntity::getJoinedAt)
                .orElse(null);
    }

    /** Bản dùng khi đã có sẵn entity hội thoại — tránh một truy vấn thừa. */
    public Instant visibleFrom(String viewerId, ConversationEntity conversation) {
        if (!conversation.isRoom()) {
            return null;
        }
        return visibleFrom(viewerId, conversation.getId());
    }

    /**
     * Mốc trọn vẹn cho những lối đọc KHÔNG tự join {@code history_cleared_at}
     * trong SQL (kho ảnh/tệp/liên kết và bộ đếm của panel thông tin): mốc muộn
     * hơn giữa mốc tham gia ở trên và mốc "xoá lịch sử phía tôi" của chính
     * {@code viewer}. Thiếu vế sau thì kho vẫn trưng nội dung người dùng vừa xoá.
     *
     * @return {@code null} khi không có giới hạn nào
     */
    public Instant visibleFromIncludingClearedHistory(ConversationMemberEntity viewer) {
        Instant joinCutoff = visibleFrom(viewer.getUserId(), viewer.getConversationId());
        Instant clearedAt = viewer.getHistoryClearedAt();
        if (joinCutoff == null) {
            return clearedAt;
        }
        if (clearedAt == null) {
            return joinCutoff;
        }
        return joinCutoff.isAfter(clearedAt) ? joinCutoff : clearedAt;
    }
}
