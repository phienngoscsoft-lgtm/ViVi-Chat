package com.example.chat.chat.sticker.personal;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.chat.userstate.UserMessageHiddenRepository;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

import java.time.Instant;

/**
 * Feature 039 — "Người này có đang xem được tin nguồn không" khi lưu sticker từ tin
 * (FR-027). Cùng luật với chuyển tiếp (feature 009/029): còn là thành viên, tin nằm sau
 * mốc được đọc lịch sử (kể cả phần đã "xoá lịch sử phía tôi"), chưa thu hồi; thêm điều
 * kiện chưa "xoá ở phía tôi" vì tin đã ẩn với người đó coi như không còn trong tay họ.
 *
 * <p>Mọi vi phạm trả CÙNG một lỗi 404 như tin không tồn tại, để không xác nhận id đoán mò.
 */
@Component
public class SourceMessageAccess {

    private final MessageRepository messageRepo;
    private final ConversationMemberRepository memberRepo;
    private final RoomHistoryVisibility historyVisibility;
    private final UserMessageHiddenRepository hiddenRepo;

    public SourceMessageAccess(MessageRepository messageRepo,
                               ConversationMemberRepository memberRepo,
                               RoomHistoryVisibility historyVisibility,
                               UserMessageHiddenRepository hiddenRepo) {
        this.messageRepo = messageRepo;
        this.memberRepo = memberRepo;
        this.historyVisibility = historyVisibility;
        this.hiddenRepo = hiddenRepo;
    }

    /** @throws ApiException 404 NOT_FOUND nếu tin không tồn tại hoặc người gọi không xem được */
    public MessageEntity requireViewable(String userId, String messageId) {
        MessageEntity message = messageRepo.jdbcFindById(messageId).orElseThrow(SourceMessageAccess::notFound);
        ConversationMemberEntity member = memberRepo
                .findById(new ConversationMemberEntity.Key(message.getConversationId(), userId))
                .orElseThrow(SourceMessageAccess::notFound);
        Instant visibleFrom = historyVisibility.visibleFromIncludingClearedHistory(member);
        boolean beforeVisibleWindow = visibleFrom != null && !message.getCreatedAt().isAfter(visibleFrom);
        if (beforeVisibleWindow
                || message.isRecalled()
                || hiddenRepo.existsByUserIdAndMessageId(userId, messageId)) {
            throw notFound();
        }
        return message;
    }

    private static ApiException notFound() {
        return ApiException.notFound("Không tìm thấy tin nhắn");
    }
}
