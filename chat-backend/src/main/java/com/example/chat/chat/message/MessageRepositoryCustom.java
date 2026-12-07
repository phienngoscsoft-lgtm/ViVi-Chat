package com.example.chat.chat.message;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

public interface MessageRepositoryCustom {
    MessageEntity jdbcSave(MessageEntity message);

    /**
     * Gộp các khoá của {@code patch} vào {@code metadata} của một tin CÒN SỐNG (chưa
     * thu hồi, chưa xoá) bằng một câu UPDATE có điều kiện.
     *
     * <p>Dành cho bước chạy nền cập nhật tin sau khi gửi (link preview). Không dùng
     * {@link #jdbcSave} ở đó: nó ghi lại cả dòng theo bản đã đọc, nên tin bị thu hồi
     * giữa lúc đọc và lúc ghi sẽ hiện lại nội dung (rà soát DB 2026-09-26, P3).
     *
     * @return {@code true} nếu tin còn sống và đã được gộp
     */
    boolean jdbcMergeMetadataIfLive(String id, Instant createdAt, MessageMetadata patch);

    /**
     * Thu hồi một tin: đặt {@code recalled_at} và xoá nội dung bằng MỘT câu UPDATE chỉ
     * chạm các cột thu hồi, có điều kiện {@code recalled_at IS NULL}.
     *
     * <p>Không dùng {@link #jdbcSave}: nó ghi lại cả dòng theo bản đã đọc, nên thay đổi
     * của luồng khác xen giữa (giải tán nhóm đặt {@code deleted_at}…) bị ghi đè (rà soát
     * DB 2026-09-26). Điều kiện trong câu UPDATE cũng tuần tự hoá hai lượt thu hồi cùng
     * lúc: lượt sau nhận {@code false} thay vì phát sự kiện lần hai.
     *
     * @param keptMetadata phần metadata được giữ lại (tham chiếu object cho job dọn tệp),
     *                     {@code null} nếu không còn gì
     * @return {@code true} nếu lượt này thu hồi được; {@code false} nếu tin đã bị thu hồi
     */
    boolean jdbcMarkRecalled(String id, Instant createdAt, Instant recalledAt, MessageMetadata keptMetadata);

    /**
     * Ba truy vấn lịch sử dưới đây nhận {@code visibleFrom} (Feature 029): mốc
     * tham gia của người xem khi nhóm tắt cờ đọc lịch sử, {@code null} khi không
     * giới hạn. Nó KHÔNG thay thế {@code history_cleared_at} mà cộng hưởng —
     * truy vấn lấy mốc muộn hơn trong hai cái.
     */
    List<MessageEntity> jdbcFindHistoryHead(String conversationId, String viewerId, Instant visibleFrom, int limit);
    List<MessageEntity> jdbcFindHistoryBefore(String conversationId, String viewerId, Instant before, String beforeId, Instant visibleFrom, int limit);
    List<MessageEntity> jdbcFindHistoryFrom(String conversationId, String viewerId, Instant from, String fromId, Instant visibleFrom, int limit);
    Optional<MessageEntity> jdbcFindBySenderIdAndClientMessageId(String senderId, String clientMessageId);

    /**
     * Khoá theo cặp (người gửi, clientMessageId) tới hết transaction hiện tại.
     *
     * <p>Bảng {@code messages} phân vùng theo {@code created_at}, nên unique index
     * bắt buộc chứa cột đó và không chặn được hai lần gửi cùng mã tin tới đồng
     * thời. Khoá này tuần tự hoá bước "tìm tin cũ rồi lưu" cho đúng cặp đó.
     */
    void lockClientMessageId(String senderId, String clientMessageId);
    Optional<MessageEntity> jdbcFindById(String id);

    /**
     * Như {@link #jdbcFindById} nhưng giữ khoá {@code FOR SHARE} trên dòng tin tới hết
     * transaction. Dùng khi sắp ghi thứ gì SUY RA từ tin này (trích đoạn trả lời, ghim,
     * cảm xúc): thu hồi phải UPDATE chính dòng đó nên xếp hàng sau, và các bước dọn của
     * nó thấy được thứ vừa ghi. Không khoá thì thứ ghi xen giữa lúc thu hồi chạy sẽ giữ
     * lại nội dung đã thu hồi (rà soát DB 2026-09-26).
     */
    Optional<MessageEntity> jdbcFindByIdForShare(String id);
    List<MessageEntity> jdbcFindAllById(List<String> ids);
    void jdbcDelete(String id, Instant createdAt);
    Optional<MessageEntity> findById(String id);
    List<MessageEntity> findAllById(Iterable<String> ids);
}
