package com.example.chat.chat.conversation.search;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MentionUtils;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.user.UserRepository;
import com.example.chat.user.ViewerFacingNames;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import jakarta.persistence.Query;
import org.springframework.stereotype.Service;

import java.time.Instant;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * Feature 018 — Search-in-Conversation: tìm tin nhắn / file trong DM hiện tại.
 *
 * <p>Bảo mật:
 * <ul>
 *   <li>Verify viewer là member của DM (404 nếu DM không tồn tại;
 *       403 nếu tồn tại nhưng viewer không phải member).</li>
 *   <li>Loại tin {@code recalled_at}, {@code deleted_at}, {@code user_message_hidden} —
 *       chung pattern với history endpoint hiện có.</li>
 *   <li>Validate {@code q} bắt buộc, 1..100 ký tự sau trim.</li>
 *   <li>Khớp bằng {@code strpos} — không có ký tự đại diện, nên user gõ {@code %}
 *       hay {@code _} chỉ khớp đúng ký tự đó.</li>
 * </ul>
 *
 * <p>Query native so khớp bằng {@code strpos(search_normalize(col), search_normalize(:query)) > 0}
 * — bỏ qua hoa/thường và bỏ qua dấu tiếng Việt (V61), rồi đi từ tin mới nhất lùi về
 * theo index {@code (conversation_id, created_at DESC)} và dừng khi đủ trang. Cố ý
 * KHÔNG dùng {@code LIKE}: xem chú thích ở chỗ dựng SQL bên dưới.
 */
@Service
public class MessageSearchService {

    static final int MAX_LIMIT = 50;
    static final int DEFAULT_LIMIT = 20;
    static final int MAX_Q_LEN = 100;
    /** Trần số người trùng tên được đưa vào điều kiện "tin nhắc tới người đó". */
    static final int MAX_MENTION_NAME_MATCHES = 20;

    @PersistenceContext
    private EntityManager em;

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;

    private final RoomHistoryVisibility historyVisibility;
    private final MentionUtils mentionUtils;
    private final ViewerFacingNames viewerFacingNames;

    public MessageSearchService(ConversationRepository conversationRepo,
                                ConversationMemberRepository memberRepo,
                                UserRepository userRepo,
                                RoomHistoryVisibility historyVisibility,
                                MentionUtils mentionUtils,
                                ViewerFacingNames viewerFacingNames) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.historyVisibility = historyVisibility;
        this.mentionUtils = mentionUtils;
        this.viewerFacingNames = viewerFacingNames;
    }

    public MessageSearchDtos.SearchPage<MessageSearchDtos.SearchHitDto> search(
            String viewerId,
            String peerId,
            String q,
            String senderId,
            Instant from,
            Instant to,
            MessageSearchDtos.SearchScope scope,
            Integer limit,
            Instant before) {

        // --- Validate input ---
        if (viewerId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        String trimmed = q == null ? "" : q.trim();
        if (trimmed.isEmpty()) {
            throw ApiException.badRequest("VALIDATION_FAILED", "Tham số 'q' bắt buộc");
        }
        if (trimmed.length() > MAX_Q_LEN) {
            throw ApiException.badRequest(
                    "VALIDATION_FAILED",
                    "Từ khoá tối đa %d ký tự".formatted(MAX_Q_LEN));
        }
        int clampLimit = clamp(limit);

        // --- Resolve conversation + membership ---
        com.example.chat.chat.conversation.ConversationEntity conversation;
        if (peerId != null && peerId.startsWith("c_")) {
            // ID conversation trực tiếp (Group Room, Self Store, hoặc DM)
            conversation = conversationRepo.findById(peerId).orElse(null);
        } else if (viewerId.equals(peerId)) {
            // Kho cá nhân ("Tài liệu của tôi") tra theo selfDmKey
            String selfDmKey = ChannelNames.selfDmKey(viewerId);
            conversation = conversationRepo.findByDmKey(selfDmKey).orElse(null);
        } else {
            // DM với người khác (peerId là userId đối phương)
            userRepo.findById(peerId).orElseThrow(() -> ApiException.notFound("Peer not found"));
            String dmKey = ChannelNames.dmKey(viewerId, peerId);
            conversation = conversationRepo.findByDmKey(dmKey).orElse(null);
        }

        if (conversation == null) {
            // Chưa có conversation → trả empty (FR-tolerant: không lỗi).
            return new MessageSearchDtos.SearchPage<>(List.of(), null);
        }
        var memberKey = new ConversationMemberEntity.Key(conversation.getId(), viewerId);
        var viewer = memberRepo.findById(memberKey).orElseThrow(() ->
                ApiException.forbidden("FORBIDDEN", "Not a member of this conversation"));

        // --- Build native SQL ---
        // Khớp chuỗi con bằng strpos, KHÔNG bằng LIKE: với LIKE planner ghép index
        // trigram (danh sách ứng viên của cả hệ thống) vào hội thoại này — từ phổ biến
        // mất tới 3,8s trên hội thoại 1 triệu tin, trong khi đi từ tin mới nhất lùi về
        // và dừng khi đủ trang chỉ mất 1,5ms (rà soát DB 2026-09-26). strpos không có
        // ký tự đại diện nên từ khoá truyền nguyên văn, không cần escape % _.
        // Không hạ chữ thường ở đây: cả cột lẫn từ khoá đi qua `search_normalize()`.
        String filterFragment;
        List<String> mentionedMemberIds = List.of();
        if (scope == MessageSearchDtos.SearchScope.FILE) {
            filterFragment = """
                    m.content_type = 'file'
                    AND strpos(search_normalize(m.metadata->>'attachment_name'),
                               search_normalize(cast(:query as text))) > 0
                    """;
        } else {
            // text scope — tin văn bản VÀ lời nhắn (caption) kèm ảnh/video/tệp/thoại:
            // caption lưu ở cùng cột `text` nhưng content_type là loại tệp, chỉ lọc
            // 'text' là sót mọi tin "ảnh + lời nhắn" (khách báo 26/11). Loại hệ
            // thống/cuộc gọi vì text của chúng là nhãn máy sinh, không ai viết ra.
            //
            // Lượt nhắc lưu dạng `<@userId>` nên tên người được nhắc không có trong
            // cột text — tìm "Phiên" sẽ sót tin "@Phiên ...". Bù bằng cách tra những
            // thành viên khớp tên rồi khớp thêm token của họ (so nguyên văn).
            mentionedMemberIds = findMemberIdsMatchingName(conversation.getId(), viewerId, trimmed);
            StringBuilder mentionClauses = new StringBuilder();
            for (int i = 0; i < mentionedMemberIds.size(); i++) {
                mentionClauses.append("    OR strpos(m.text, :mention").append(i).append(") > 0\n");
            }
            filterFragment = """
                    m.content_type IN ('text', 'image', 'video', 'file', 'audio')
                    AND (strpos(search_normalize(m.text), search_normalize(cast(:query as text))) > 0
                    """ + mentionClauses + ")\n";
        }

        StringBuilder sql = new StringBuilder("""
                SELECT m.* FROM messages m
                WHERE m.conversation_id = :cid
                  AND m.recalled_at IS NULL
                  AND m.deleted_at IS NULL
                  AND
                """);
        sql.append(filterFragment);
        sql.append("""
                  AND NOT EXISTS (
                      SELECT 1 FROM user_message_hidden h
                      WHERE h.user_id = :viewerId AND h.message_id = m.id
                  )
                """);
        if (senderId != null && !senderId.isBlank()) {
            sql.append(" AND m.sender_id = :senderId\n");
        }
        // Tìm kiếm là lối rò dễ quên nhất: nó không đi qua truy vấn lịch sử nên
        // không tự hưởng sàn thời gian ở đó — phải tự lấy CẢ mốc tham gia (Feature
        // 029 FR-020) LẪN mốc "xoá lịch sử phía tôi" (sót vế sau tới rà soát DB 2026-09-26).
        Instant visibleFrom = historyVisibility.visibleFromIncludingClearedHistory(viewer);
        if (visibleFrom != null) sql.append(" AND m.created_at > :visibleFrom\n");
        if (from != null) sql.append(" AND m.created_at >= :from\n");
        if (to   != null) sql.append(" AND m.created_at <= :to\n");
        if (before != null) sql.append(" AND m.created_at < :before\n");
        sql.append(" ORDER BY m.created_at DESC LIMIT :lim");

        Query query = em.createNativeQuery(sql.toString(), MessageEntity.class)
                .setParameter("cid", conversation.getId())
                .setParameter("viewerId", viewerId)
                .setParameter("query", trimmed)
                .setParameter("lim", clampLimit + 1); // +1 để biết hasMore
        for (int i = 0; i < mentionedMemberIds.size(); i++) {
            query.setParameter("mention" + i, MentionUtils.reference(mentionedMemberIds.get(i)));
        }
        if (visibleFrom != null) query.setParameter("visibleFrom", visibleFrom);
        if (senderId != null && !senderId.isBlank()) query.setParameter("senderId", senderId);
        if (from   != null) query.setParameter("from", from);
        if (to     != null) query.setParameter("to", to);
        if (before != null) query.setParameter("before", before);

        @SuppressWarnings("unchecked")
        List<MessageEntity> rows = (List<MessageEntity>) query.getResultList();

        boolean hasMore = rows.size() > clampLimit;
        var page = hasMore ? rows.subList(0, clampLimit) : rows;
        Map<String, String> nicknames = nicknamesOfMentioned(viewerId, page);
        var items = page.stream().map(m -> toHit(m, nicknames)).toList();
        Instant nextBefore = hasMore && !items.isEmpty()
                ? items.get(items.size() - 1).createdAt() : null;
        return new MessageSearchDtos.SearchPage<>(items, nextBefore);
    }

    private static int clamp(Integer limit) {
        if (limit == null || limit <= 0) return DEFAULT_LIMIT;
        return Math.min(limit, MAX_LIMIT);
    }

    /**
     * Thành viên hội thoại có tên hiển thị HOẶC tên gợi nhớ (người xem đặt) chứa
     * từ khoá. Bỏ {@code @} đầu để gõ "@Phiên" cũng khớp như gõ "Phiên".
     */
    private List<String> findMemberIdsMatchingName(String conversationId, String viewerId, String query) {
        String name = query.startsWith("@") ? query.substring(1).trim() : query;
        if (name.isEmpty()) return List.of();

        @SuppressWarnings("unchecked")
        List<String> ids = em.createNativeQuery("""
                SELECT u.id FROM conversation_members cm
                JOIN users u ON u.id = cm.user_id
                LEFT JOIN user_nicknames n ON n.user_id = :viewerId AND n.target_id = u.id
                WHERE cm.conversation_id = :cid
                  AND (strpos(search_normalize(u.display_name), search_normalize(cast(:name as text))) > 0
                       OR strpos(search_normalize(n.nickname), search_normalize(cast(:name as text))) > 0)
                LIMIT :lim
                """)
                .setParameter("cid", conversationId)
                .setParameter("viewerId", viewerId)
                .setParameter("name", name)
                .setParameter("lim", MAX_MENTION_NAME_MATCHES)
                .getResultList();
        return ids;
    }

    /** Tên gợi nhớ người xem đặt cho những người được nhắc trong trang kết quả. */
    private Map<String, String> nicknamesOfMentioned(String viewerId, List<MessageEntity> page) {
        Set<String> mentioned = new HashSet<>();
        for (MessageEntity m : page) {
            mentioned.addAll(mentionUtils.mentionedUserIds(m.getText()));
        }
        return viewerFacingNames.forTargets(viewerId, mentioned);
    }

    private MessageSearchDtos.SearchHitDto toHit(MessageEntity m, Map<String, String> nicknames) {
        return new MessageSearchDtos.SearchHitDto(
                m.getId(),
                m.getSenderId(),
                m.getContentType(),
                // Nội dung lưu lượt nhắc dạng `<@userId>`; FE vẽ snippet bằng chữ
                // thuần nên phải dịch sẵn thành "@Tên" — đúng tên người xem tự đặt
                // như trong khung chat.
                mentionUtils.resolveMentions(m.getText(), nicknames),
                m.getAttachmentName(),
                m.getAttachmentUrl(),
                m.getAttachmentMime(),
                m.getAttachmentSize(),
                m.getCreatedAt()
        );
    }
}
