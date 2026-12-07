package com.example.chat.chat.conversation;

import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

import java.util.List;

public interface ConversationSummaryRepository extends Repository<ConversationEntity, String> {

    /**
     * Lấy danh sách DM của viewer kèm tin nhắn cuối non-deleted, kèm trạng
     * thái pin / mute của viewer (Feature 013).
     * <p>
     * Sort: pinned trên cùng theo {@code pinned_at DESC NULLS LAST}, rồi
     * theo {@code last_message.created_at DESC} (FR-009).
     * <p>
     * Dùng INNER JOIN LATERAL nên hội thoại không có tin nhắn nào (FR-011) hoặc
     * tất cả tin đã bị soft-delete sẽ KHÔNG xuất hiện.
     * <p>
     * Cắt 200 ký tự text ở server (FR-012). Hard cap 200 dòng để chống
     * pathological case.
     */
    @Query(value = """
            select
                c.id                                              as "conversationId",
                c.type                                            as "type",
                peer.id                                           as "peerId",
                peer.username                                     as "peerUsername",
                coalesce(nick.nickname, peer.display_name)        as "peerDisplayName",
                cast(null as text)                                as "name",
                cast(null as text)                                as "avatarUrl",
                peer.avatar_base_key                              as "avatarBaseKey",
                peer.avatar_mime                                  as "avatarMime",
                cast(null as integer)                             as "memberCount",
                cast(null as text)                                as "lastMessageSenderDisplayName",
                last_msg.id                                       as "lastMessageId",
                last_msg.sender_id                                as "lastMessageSenderId",
                substring(last_msg.text from 1 for 200)           as "lastMessageText",
                last_msg.content_type                             as "lastMessageContentType",
                last_msg.recalled_at                              as "lastMessageRecalledAt",
                cast(extract(epoch from last_msg.created_at) * 1000 as bigint)
                                                                   as "lastMessageTs",
                me.pinned_at                                      as "pinnedAt",
                me.muted_until                                    as "mutedUntil",
                me.assigned_tag_id                                as "assignedTagId",
                me.is_moved_to_khac                               as "isMovedToKhac",
                -- PERF-04: dừng đếm ở 100. Trước đây count(*) chạy hết số tin chưa đọc
                -- — đo được 396ms trên hội thoại 1 triệu tin — trong khi UI chỉ hiển
                -- thị "99+". Cap giữ nguyên thứ hiển thị được, đổi chi phí từ
                -- O(số tin chưa đọc) về O(100). Đo lại sau khi sửa: 0,7ms.
                --
                -- ĐỪNG BỎ "order by created_at desc": nó không đổi kết quả đếm nhưng
                -- đổi kế hoạch thực thi. Không có nó, Postgres chọn Bitmap Index Scan —
                -- phải dựng bitmap cho TOÀN BỘ tin của hội thoại trước khi lấy 100 dòng
                -- đầu, nên "limit 100" gần như vô tác dụng (đo được 47ms). Có order by
                -- thì dùng Index Scan theo thứ tự và dừng ngay khi đủ 100.
                (select count(*)::int from (
                    select 1 from messages m
                     where m.conversation_id = c.id
                       and m.sender_id <> :viewerId
                       and m.deleted_at is null
                       -- Tin đã thu hồi không còn nội dung, tin đã "xoá ở phía tôi"
                       -- thì viewer không thấy nữa — đếm chúng là chưa đọc sẽ để lại
                       -- badge đỏ mà mở vào không có gì để đọc.
                       and m.recalled_at is null
                       and not exists (
                           select 1 from user_message_hidden h
                           where h.user_id = :viewerId and h.message_id = m.id
                       )
                       and (me.history_cleared_at is null or m.created_at > me.history_cleared_at)
                       -- Badge chỉ đếm tin phát sinh TỪ KHI người này vào nhóm.
                       -- Cờ allow_new_member_read_history (Feature 029 FR-020)
                       -- quyết định thành viên mới có ĐƯỢC XEM lịch sử cũ hay
                       -- không, nhưng lịch sử cũ không bao giờ là "chưa đọc" của
                       -- họ: trước đây nhóm cho đọc lịch sử làm badge nhảy thẳng
                       -- lên bằng tổng số tin của cả hội thoại ngay khi vừa được
                       -- thêm. Dùng >= vì joined_at lấy từ now() của transaction
                       -- nên có thể trùng đúng mốc tin hệ thống "đã thêm X".
                       and (c.type = 'dm' or m.created_at >= me.joined_at)
                       and (me.last_read_at is null or m.created_at > me.last_read_at)
                     order by m.created_at desc
                     limit 100
                ) capped)                                         as "unreadCount"
            from conversations c
            join conversation_members me
                on me.conversation_id = c.id and me.user_id = :viewerId
            join conversation_members peer_mem
                on peer_mem.conversation_id = c.id and peer_mem.user_id <> :viewerId
            join users peer on peer.id = peer_mem.user_id
            left join user_nicknames nick
                on nick.user_id = :viewerId and nick.target_id = peer.id
            join lateral (
                select m.id, m.sender_id, m.text, m.content_type, m.recalled_at, m.created_at
                from messages m
                where m.conversation_id = c.id
                  and m.deleted_at is null
                  and (me.history_cleared_at is null or m.created_at > me.history_cleared_at)
                       -- Feature 029 FR-020 — bản xem trước là lối rò dễ quên nhất
                       -- vì nó không nằm trong màn chat. Truy vấn trả nhiều hội thoại
                       -- nên phải tra cờ ngay trong SQL (lệch QĐ-C) — dùng chung bản
                       -- SQL của luật với tìm kiếm toàn cục, xem RoomHistoryVisibility.
                       and\s""" + RoomHistoryVisibility.SQL_READABLE_UNDER_JOIN_CUTOFF + """

                  and not exists (
                      select 1 from user_message_hidden h
                      where h.user_id = :viewerId and h.message_id = m.id
                  )
                order by m.created_at desc
                limit 1
            ) last_msg on true
            where c.type = 'dm'
            order by me.pinned_at desc nulls last, last_msg.created_at desc
            fetch first 200 rows only
            """, nativeQuery = true)
    List<ConversationSummaryRow> listForUser(@Param("viewerId") String viewerId);

    /**
     * Feature 014 — List ROOM conversations cho viewer (chưa soft-deleted).
     * Trả thêm name/avatarUrl/memberCount + tên hiển thị người gửi tin cuối.
     *
     * <p>Feature 030 — Query này gánh luôn kho cá nhân (`type = 'self'`) thay vì
     * có query thứ ba: kho cũng không có "đối phương", cũng cần
     * {@code left join lateral} (kho mới tạo chưa có tin nào), nên mọi thứ khác
     * DM ở query trên đều đúng với nó. Riêng {@code unreadCount} tự ra 0 nhờ
     * điều kiện {@code m.sender_id <> :viewerId} — trong kho mọi tin đều do
     * chính chủ gửi.
     */
    @Query(value = """
            select
                c.id                                              as "conversationId",
                c.type                                            as "type",
                cast(null as text)                                as "peerId",
                cast(null as text)                                as "peerUsername",
                cast(null as text)                                as "peerDisplayName",
                c.name                                            as "name",
                c.avatar_url                                      as "avatarUrl",
                c.avatar_base_key                                 as "avatarBaseKey",
                c.avatar_mime                                     as "avatarMime",
                (select count(*)::int from conversation_members cm
                 where cm.conversation_id = c.id)                 as "memberCount",
                coalesce(nick.nickname, sender.display_name)       as "lastMessageSenderDisplayName",
                last_msg.id                                       as "lastMessageId",
                last_msg.sender_id                                as "lastMessageSenderId",
                substring(last_msg.text from 1 for 200)           as "lastMessageText",
                last_msg.content_type                             as "lastMessageContentType",
                last_msg.recalled_at                              as "lastMessageRecalledAt",
                cast(extract(epoch from last_msg.created_at) * 1000 as bigint)
                                                                   as "lastMessageTs",
                me.pinned_at                                      as "pinnedAt",
                me.muted_until                                    as "mutedUntil",
                me.assigned_tag_id                                as "assignedTagId",
                me.is_moved_to_khac                               as "isMovedToKhac",
                -- PERF-04: xem ghi chú ở listForUser — dừng đếm ở 100, và "order by"
                -- là bắt buộc để Postgres dừng sớm thay vì dựng bitmap toàn hội thoại.
                (select count(*)::int from (
                    select 1 from messages m
                     where m.conversation_id = c.id
                       and m.sender_id <> :viewerId
                       and m.deleted_at is null
                       -- Tin đã thu hồi không còn nội dung, tin đã "xoá ở phía tôi"
                       -- thì viewer không thấy nữa — đếm chúng là chưa đọc sẽ để lại
                       -- badge đỏ mà mở vào không có gì để đọc.
                       and m.recalled_at is null
                       and not exists (
                           select 1 from user_message_hidden h
                           where h.user_id = :viewerId and h.message_id = m.id
                       )
                       and (me.history_cleared_at is null or m.created_at > me.history_cleared_at)
                       -- Badge chỉ đếm tin phát sinh TỪ KHI người này vào nhóm.
                       -- Cờ allow_new_member_read_history (Feature 029 FR-020)
                       -- quyết định thành viên mới có ĐƯỢC XEM lịch sử cũ hay
                       -- không, nhưng lịch sử cũ không bao giờ là "chưa đọc" của
                       -- họ: trước đây nhóm cho đọc lịch sử làm badge nhảy thẳng
                       -- lên bằng tổng số tin của cả hội thoại ngay khi vừa được
                       -- thêm. Dùng >= vì joined_at lấy từ now() của transaction
                       -- nên có thể trùng đúng mốc tin hệ thống "đã thêm X".
                       and (c.type = 'dm' or m.created_at >= me.joined_at)
                       and (me.last_read_at is null or m.created_at > me.last_read_at)
                     order by m.created_at desc
                     limit 100
                ) capped)                                         as "unreadCount"
            from conversations c
            join conversation_members me
                on me.conversation_id = c.id and me.user_id = :viewerId
            left join lateral (
                select m.id, m.sender_id, m.text, m.content_type, m.recalled_at, m.created_at
                from messages m
                where m.conversation_id = c.id
                  and m.deleted_at is null
                  and (me.history_cleared_at is null or m.created_at > me.history_cleared_at)
                       -- Feature 029 FR-020 — bản xem trước là lối rò dễ quên nhất
                       -- vì nó không nằm trong màn chat. Truy vấn trả nhiều hội thoại
                       -- nên phải tra cờ ngay trong SQL (lệch QĐ-C) — dùng chung bản
                       -- SQL của luật với tìm kiếm toàn cục, xem RoomHistoryVisibility.
                       and\s""" + RoomHistoryVisibility.SQL_READABLE_UNDER_JOIN_CUTOFF + """

                  and not exists (
                      select 1 from user_message_hidden h
                      where h.user_id = :viewerId and h.message_id = m.id
                  )
                order by m.created_at desc
                limit 1
            ) last_msg on true
            left join users sender on sender.id = last_msg.sender_id
            left join user_nicknames nick
                on nick.user_id = :viewerId and nick.target_id = sender.id
            where c.type in ('room', 'self')
              and c.deleted_at is null
            order by me.pinned_at desc nulls last, last_msg.created_at desc
            fetch first 200 rows only
            """, nativeQuery = true)
    List<ConversationSummaryRow> listRoomsAndSelfForUser(@Param("viewerId") String viewerId);

    /**
     * Số tin chưa đọc của một user mà push mang theo — tổng dùng làm số badge trên icon app.
     *
     * <p>PERF-02: trước đây đường push gọi {@code listForUser} + {@code listRoomsForUser}
     * (mỗi query kéo về tới 200 dòng đầy đủ kèm tin nhắn cuối, avatar…) chỉ để cộng lại
     * thành <b>một số nguyên</b>, và lặp như vậy cho <b>từng</b> người nhận của <b>mỗi</b>
     * tin nhắn. Query này trả thẳng con số cần dùng.
     *
     * <p>Mỗi hội thoại vẫn cap ở 100 như PERF-04, nên badge phản ánh đúng cho tới ngưỡng
     * đó — chủ ý, thống nhất với cách hiển thị "99+" của UI.
     *
     * <p>Hội thoại đang tắt thông báo KHÔNG góp vào tổng: app tự tính lại số này lúc
     * đang mở ({@code totalUnreadCountProvider} phía client) và cũng bỏ chúng ra. Hai
     * phía đếm khác luật thì số trên icon nhảy qua lại giữa hai giá trị — đọc hết tin
     * rồi mà push kế tiếp vẫn đặt lại số của nhóm đã tắt tiếng.
     *
     * <p>Trả kèm số chưa đọc của riêng {@code conversationId} (hội thoại mà push nói tới,
     * {@code null} nếu không có) trong cùng một lượt quét: Android gắn số này vào thông
     * báo của hội thoại, vì launcher kiểu Xiaomi / Samsung cộng số trên từng thông báo
     * để ra số trên icon. Lấy từ cùng truy vấn để luật đếm không có bản sao thứ hai.
     */
    @Query(value = """
            select coalesce(sum(per_conv.unread), 0)::int as "total",
                   coalesce(sum(per_conv.unread) filter (
                       where me.conversation_id = cast(:conversationId as text)
                   ), 0)::int as "inConversation"
            from conversation_members me
            join conversations c
                on c.id = me.conversation_id and c.deleted_at is null
            cross join lateral (
                select count(*)::int as unread from (
                    select 1 from messages m
                     where m.conversation_id = me.conversation_id
                       and m.sender_id <> :viewerId
                       and m.deleted_at is null
                       and m.recalled_at is null
                       and not exists (
                           select 1 from user_message_hidden h
                           where h.user_id = :viewerId and h.message_id = m.id
                       )
                       and (me.history_cleared_at is null or m.created_at > me.history_cleared_at)
                       -- Badge chỉ đếm tin phát sinh TỪ KHI người này vào nhóm.
                       -- Cờ allow_new_member_read_history (Feature 029 FR-020)
                       -- quyết định thành viên mới có ĐƯỢC XEM lịch sử cũ hay
                       -- không, nhưng lịch sử cũ không bao giờ là "chưa đọc" của
                       -- họ: trước đây nhóm cho đọc lịch sử làm badge nhảy thẳng
                       -- lên bằng tổng số tin của cả hội thoại ngay khi vừa được
                       -- thêm. Dùng >= vì joined_at lấy từ now() của transaction
                       -- nên có thể trùng đúng mốc tin hệ thống "đã thêm X".
                       and (c.type = 'dm' or m.created_at >= me.joined_at)
                       and (me.last_read_at is null or m.created_at > me.last_read_at)
                     -- Bắt buộc, xem ghi chú ở listForUser: không có order by thì
                     -- Postgres dựng bitmap toàn hội thoại và limit mất tác dụng.
                     order by m.created_at desc
                     limit 100
                ) capped
            ) per_conv
            where me.user_id = :viewerId
              and (me.muted_until is null or me.muted_until <= now())
            """, nativeQuery = true)
    UnreadBadgeCounts unreadBadgeCountsFor(@Param("viewerId") String viewerId,
                                           @Param("conversationId") String conversationId);

    /**
     * Tìm danh sách các thành viên trong hội thoại mà HIỆN TẠI không có bất kỳ
     * tin nhắn nào được hiển thị (vì họ đã xoá cuộc trò chuyện hoặc vừa mới tham gia).
     * Dùng để gửi tín hiệu `message.notify` qua kênh system khi có tin nhắn mới,
     * ép client của họ tải lại cuộc trò chuyện và hiển thị.
     */
    @Query(value = """
            select cm.user_id
            from conversation_members cm
            where cm.conversation_id = :conversationId
              and not exists (
                  select 1 from messages m
                  where m.conversation_id = :conversationId
                    and m.deleted_at is null
                    and m.recalled_at is null
                    and m.created_at > coalesce(cm.history_cleared_at, '1970-01-01'::timestamp)
                    and not exists (
                        select 1 from user_message_hidden h
                        where h.user_id = cm.user_id and h.message_id = m.id
                    )
              )
            """, nativeQuery = true)
    List<String> findMembersWithoutVisibleMessages(@Param("conversationId") String conversationId);
}
