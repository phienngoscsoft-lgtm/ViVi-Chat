package com.example.chat.chat.message;

import com.example.chat.common.ApiException;

import java.time.Instant;
import java.util.List;

/**
 * Chọn "cửa sổ" tin nhắn cho một trang lịch sử — dùng chung cho DM và room để
 * hai luồng không trôi khác nhau về ngữ nghĩa cursor.
 *
 * <p>Hai chế độ loại trừ nhau:
 * <ul>
 *   <li>{@code before} — phân trang lùi (mặc định). Cursor là messageId hoặc
 *       epoch millis.</li>
 *   <li>{@code until} — "nhảy tới tin": trả liền một mạch từ tin mốc tới tin mới
 *       nhất, để client mở bookmark / kết quả tìm kiếm bằng MỘT request thay vì
 *       lặp phân trang lùi hàng chục lượt.</li>
 * </ul>
 */
public final class MessageHistoryWindow {

    /**
     * Trần số tin trả về một lượt ở chế độ {@code until}. Đủ xa để gần như mọi
     * lần nhảy chỉ tốn một request, vẫn chặn payload phình vô hạn khi tin mốc
     * nằm sâu hàng chục nghìn tin. Vượt trần ⇒ phần bị cắt là phần CŨ nhất, tức
     * tin mốc không nằm trong kết quả và client tự lùi tiếp.
     */
    public static final int JUMP_WINDOW_MAX = 500;

    private MessageHistoryWindow() {
    }

    /**
     * @param rows            tin của trang, thứ tự mới → cũ
     * @param hasMore         còn tin cũ hơn {@code rows} cuối cùng hay không
     * @param beforeTimestamp cận trên của cửa sổ (null khi trang chạm tới tin mới nhất)
     */
    public record Page(List<MessageEntity> rows, boolean hasMore, Instant beforeTimestamp) {
    }

    /**
     * @param visibleFrom Feature 029 — mốc tham gia của người xem khi nhóm tắt cờ
     *                    đọc lịch sử; {@code null} khi không giới hạn. Đi kèm cả
     *                    hai chế độ: nhảy tới tin cũng phải chặn, nếu không thì
     *                    bookmark và kết quả tìm kiếm thành lối rò.
     */
    public static Page load(MessageRepository messageRepo, String conversationId, String viewerId,
                            String before, String until, Instant visibleFrom, int pageSize) {
        if (until != null && !until.isBlank()) {
            return jumpTo(messageRepo, conversationId, viewerId, until, visibleFrom);
        }
        return pageBefore(messageRepo, conversationId, viewerId, before, visibleFrom, pageSize);
    }

    private static Page jumpTo(MessageRepository messageRepo, String conversationId, String viewerId,
                               String untilMessageId, Instant visibleFrom) {
        MessageEntity anchor = messageRepo.jdbcFindById(untilMessageId)
                .filter(m -> conversationId.equals(m.getConversationId()))
                .orElseThrow(() -> ApiException.notFound("Message not found"));

        // Tin mốc nằm trước mốc tham gia → coi như không tồn tại với người này,
        // thay vì trả về một cửa sổ rỗng khó hiểu.
        if (visibleFrom != null && !anchor.getCreatedAt().isAfter(visibleFrom)) {
            throw ApiException.notFound("Message not found");
        }

        List<MessageEntity> rows = messageRepo.jdbcFindHistoryFrom(
                conversationId, viewerId, anchor.getCreatedAt(), anchor.getId(), visibleFrom, JUMP_WINDOW_MAX);
        boolean hasMore = !rows.isEmpty()
                && hasOlderThan(messageRepo, conversationId, viewerId, rows.get(rows.size() - 1), visibleFrom);
        return new Page(rows, hasMore, null);
    }

    private static Page pageBefore(MessageRepository messageRepo, String conversationId, String viewerId,
                                   String before, Instant visibleFrom, int pageSize) {
        Instant beforeTimestamp = null;
        String beforeId = null;
        if (before != null && !before.isBlank()) {
            try {
                beforeTimestamp = Instant.ofEpochMilli(Long.parseLong(before));
            } catch (NumberFormatException notEpoch) {
                var cursor = messageRepo.jdbcFindById(before);
                if (cursor.isPresent()) {
                    beforeTimestamp = cursor.get().getCreatedAt();
                    beforeId = cursor.get().getId();
                }
            }
        }

        // Lấy dư 1 tin để biết còn trang sau mà không cần đếm.
        int fetchLimit = pageSize + 1;
        List<MessageEntity> rows = beforeTimestamp == null
                ? messageRepo.jdbcFindHistoryHead(conversationId, viewerId, visibleFrom, fetchLimit)
                : messageRepo.jdbcFindHistoryBefore(conversationId, viewerId, beforeTimestamp, beforeId,
                        visibleFrom, fetchLimit);

        boolean hasMore = rows.size() > pageSize;
        return new Page(hasMore ? rows.subList(0, pageSize) : rows, hasMore, beforeTimestamp);
    }

    private static boolean hasOlderThan(MessageRepository messageRepo, String conversationId, String viewerId,
                                        MessageEntity oldest, Instant visibleFrom) {
        return !messageRepo.jdbcFindHistoryBefore(
                conversationId, viewerId, oldest.getCreatedAt(), oldest.getId(), visibleFrom, 1).isEmpty();
    }
}
