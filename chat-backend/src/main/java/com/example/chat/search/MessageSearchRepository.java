package com.example.chat.search;

import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.util.List;

/**
 * Tìm tin nhắn (tab Tin nhắn) và tệp (tab Tệp) trong mọi DM/nhóm của viewer. Khớp
 * CHUỖI CON, bỏ qua hoa/thường VÀ bỏ qua dấu tiếng Việt — cột và từ khoá cùng đi qua
 * {@code search_normalize()} (V61), nên gõ "hop" ra "họp" và ngược lại.
 *
 * <h2>Vì sao duyệt theo từng hội thoại của viewer, bằng {@code strpos}</h2>
 *
 * <p>Bản trước lọc chữ trên TOÀN BỘ bảng {@code messages} bằng {@code LIKE} (dùng index
 * trigram) rồi mới lọc theo hội thoại của viewer và sắp xếp. Chi phí vì thế tăng theo
 * số tin khớp của CẢ HỆ THỐNG, không phải của người tìm. Đo trên 3 triệu tin (rà soát
 * DB 2026-09-26): từ phổ biến "message" mất 2,6s với một user KHÔNG có tin nào chứa
 * nó, 18s với user có hội thoại 1 triệu tin; từ 1–2 ký tự (index trigram không dùng
 * được) quét trọn bảng ~1s.
 *
 * <p>Bản này đảo lại: với MỖI hội thoại của viewer, đi từ tin mới nhất lùi về (index
 * {@code (conversation_id, created_at DESC)}) và dừng ngay khi đủ {@code :resultLimit}
 * tin khớp ({@code LATERAL … LIMIT}), rồi gộp và cắt lần nữa. Từ phổ biến dừng rất sớm;
 * từ hiếm thì duyệt hết — nhưng chỉ tin của chính người tìm.
 *
 * <p>Khớp bằng {@code strpos(…) > 0} chứ KHÔNG bằng {@code LIKE} là có chủ đích: với
 * {@code LIKE} planner vẫn ghép index trigram vào TỪNG hội thoại (đo được 9,7s cho từ
 * phổ biến); {@code strpos} không index nào trả lời được nên kế hoạch luôn là duyệt
 * theo thời gian. Kèm lợi ích phụ: là phép "chứa chuỗi" thuần, không có ký tự đại diện
 * — từ khoá truyền vào nguyên văn, không cần escape {@code %}/{@code _}.
 *
 * <p>Optional filter (dùng "sentinel" thay vì NULL để tránh ambiguity của param
 * type trong native query):
 * <ul>
 *   <li>{@code senderId}: chuỗi rỗng → không lọc; có giá trị → chỉ tin do user này gửi.</li>
 *   <li>{@code fromMs} / {@code toMs}: 0 → không lọc; > 0 → lọc theo khoảng
 *       {@code [from, to)} tính bằng epoch milliseconds.</li>
 * </ul>
 */
public interface MessageSearchRepository extends Repository<MessageEntity, String> {

    /**
     * Mở đầu chung của hai truy vấn: cột kết quả, rồi duyệt từng hội thoại của viewer.
     * Phần nối tiếp phải khai báo cột {@code snippet} của tin rồi mở {@code from messages m}.
     */
    String HITS_PER_VIEWER_CONVERSATION = """
            select
                m.id                                              as "messageId",
                m.conversation_id                                 as "conversationId",
                case when c.type = 'dm' then peer.id else c.id end as "peerId",
                case when c.type = 'dm' then peer.username else null end as "peerUsername",
                case when c.type = 'dm'
                     then coalesce(peer_nick.nickname, peer.display_name)
                     else coalesce(c.name, 'Nhóm') end               as "peerDisplayName",
                case when c.type = 'dm' then peer.avatar_base_key else c.avatar_base_key end as "peerAvatarBaseKey",
                case when c.type = 'dm' then peer.avatar_mime else c.avatar_mime end as "peerAvatarMime",
                m.sender_id                                       as "senderId",
                coalesce(sender_nick.nickname, sender.display_name) as "senderDisplayName",
                m.snippet                                         as "snippet",
                cast(extract(epoch from m.created_at) * 1000 as bigint)
                                                                   as "ts"
            from conversation_members me
            join conversations c on c.id = me.conversation_id and c.type in ('dm', 'room')
            cross join lateral (
                select m.id, m.conversation_id, m.sender_id, m.created_at,
            """;

    /**
     * Khép lại chung: điều kiện "người xem còn được thấy tin này", đi từ tin mới nhất và
     * dừng khi đủ, rồi các join lấy tên/avatar hiển thị. Một bản duy nhất cho cả hai tab
     * — trước đây hai truy vấn chép nguyên văn nên phải vá lỗi rò lịch sử hai lần.
     */
    String VISIBLE_NEWEST_FIRST_WITH_DISPLAY_NAMES = """
                  and m.deleted_at is null
                  and m.recalled_at is null
                  and (:senderId = '' or m.sender_id = :senderId)
                  and m.created_at >= to_timestamp(:fromMs / 1000.0)
                  and (:toMs = 0 or m.created_at < to_timestamp(:toMs / 1000.0))
                  -- Chỉ phần lịch sử người xem còn được thấy: mốc "xoá lịch sử phía tôi"
                  -- và mốc tham gia của nhóm tắt cờ đọc lịch sử cũ (Feature 029).
                  and (me.history_cleared_at is null or m.created_at > me.history_cleared_at)
                  and\s""" + RoomHistoryVisibility.SQL_READABLE_UNDER_JOIN_CUTOFF + """

                  and not exists (
                      select 1 from user_message_hidden h
                      where h.user_id = :viewerId and h.message_id = m.id
                  )
                order by m.created_at desc
                limit :resultLimit
            ) m
            left join conversation_members peer_mem
                on peer_mem.conversation_id = c.id and peer_mem.user_id <> :viewerId and c.type = 'dm'
            left join users peer on peer.id = peer_mem.user_id
            join users sender on sender.id = m.sender_id
            -- Tên gợi nhớ người tìm tự đặt phải thắng tên hiển thị toàn cục, y
            -- như danh sách hội thoại; nếu không thì cùng một người mang hai tên
            -- ở hai khung cạnh nhau.
            left join user_nicknames peer_nick
                on peer_nick.user_id = :viewerId and peer_nick.target_id = peer.id
            left join user_nicknames sender_nick
                on sender_nick.user_id = :viewerId and sender_nick.target_id = sender.id
            where me.user_id = :viewerId
            order by m.created_at desc
            fetch first :resultLimit rows only
            """;

    /** Tab Tin nhắn — khớp nội dung chữ; snippet cắt {@code :snippetLimit} ký tự đầu. */
    @Query(value = HITS_PER_VIEWER_CONVERSATION + """
                       substring(m.text from 1 for :snippetLimit) as snippet
                from messages m
                where m.conversation_id = me.conversation_id
                  -- Tin hệ thống không phải nội dung ai đó viết ra, và text của nó
                  -- chứa tham chiếu `<@userId>` chứ không chứa tên — khớp từ khoá ở
                  -- đây chỉ tạo kết quả rác.
                  and m.content_type <> 'system'
                  and m.text is not null
                  and strpos(search_normalize(m.text), search_normalize(cast(:query as text))) > 0
            """ + VISIBLE_NEWEST_FIRST_WITH_DISPLAY_NAMES, nativeQuery = true)
    List<MessageHitRow> search(
            @Param("viewerId") String viewerId,
            @Param("query") String query,
            @Param("senderId") String senderId,
            @Param("fromMs") long fromMs,
            @Param("toMs") long toMs,
            @Param("snippetLimit") int snippetLimit,
            @Param("resultLimit") int resultLimit);

    /** Tab Tệp — khớp tên tệp đính kèm; snippet là chính tên tệp. */
    @Query(value = HITS_PER_VIEWER_CONVERSATION + """
                       m.metadata->>'attachment_name' as snippet
                from messages m
                where m.conversation_id = me.conversation_id
                  and m.metadata->>'attachment_name' is not null
                  and strpos(search_normalize(m.metadata->>'attachment_name'),
                             search_normalize(cast(:query as text))) > 0
            """ + VISIBLE_NEWEST_FIRST_WITH_DISPLAY_NAMES, nativeQuery = true)
    List<MessageHitRow> searchFiles(
            @Param("viewerId") String viewerId,
            @Param("query") String query,
            @Param("senderId") String senderId,
            @Param("fromMs") long fromMs,
            @Param("toMs") long toMs,
            @Param("resultLimit") int resultLimit);
}
