package com.example.chat.chat.conversation.info;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.chat.conversation.UserNicknameRepository;
import com.example.chat.chat.conversation.UserNicknameEntity;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import jakarta.persistence.Query;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;

/**
 * Feature 013 — Service tổng hợp thông tin một conversation cho panel info:
 * peer rút gọn + trạng thái pin/mute của viewer + 3 counter media/file/link.
 *
 * Verify membership: viewer phải là thành viên của conversation, ngược lại
 * ném 403 (FR-034).
 */
@Service
public class ConversationInfoService {

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final AvatarProperties props;
    private final MessageRepository messageRepo;
    private final UserNicknameRepository nicknameRepo;
    private final RoomHistoryVisibility historyVisibility;

    @PersistenceContext
    private EntityManager em;

    public ConversationInfoService(ConversationRepository conversationRepo,
                                   ConversationMemberRepository memberRepo,
                                   UserRepository userRepo,
                                   AvatarProperties props,
                                   MessageRepository messageRepo,
                                   UserNicknameRepository nicknameRepo,
                                   RoomHistoryVisibility historyVisibility) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.props = props;
        this.messageRepo = messageRepo;
        this.nicknameRepo = nicknameRepo;
        this.historyVisibility = historyVisibility;
    }

    /**
     * Lấy info theo conversationId — verify member, trả 403 nếu không phải.
     *
     * <p>{@code readOnly} để cả chục truy vấn của một lượt đọc dùng CHUNG một kết nối
     * DB. Không có transaction thì mỗi lời gọi repository mượn-trả kết nối riêng, và
     * lúc đông người mỗi lần mượn lại phải xếp hàng: đo được p50 732ms dưới tải so với
     * ~15ms khi đứng riêng (PERF-09).
     */
    @Transactional(readOnly = true)
    public ConversationInfoDtos.ConversationInfoDto getInfo(String viewerId, String conversationId) {
        var conversation = conversationRepo.findById(conversationId).orElse(null);
        if (conversation == null) {
            // Client có thể truyền dm-key tổng hợp (cặp chưa từng chat) — map về
            // lookup theo peer để trả info rỗng thay vì 404.
            var peerId = ChannelNames.peerFromDmKey(conversationId, viewerId);
            if (peerId != null) {
                try {
                    return getInfoByPeer(viewerId, peerId);
                } catch (ApiException e) {
                    // peer không tồn tại → rơi xuống 404 "Conversation not found"
                }
            }
            throw ApiException.notFound("Conversation not found");
        }
        var members = memberRepo.findByConversationId(conversationId);
        var viewerMember = members.stream()
                .filter(m -> m.getUserId().equals(viewerId))
                .findFirst()
                .orElseThrow(() -> ApiException.forbidden(
                        "FORBIDDEN", "Not a member of this conversation"));
        return buildInfo(conversation, members, viewerMember);
    }

    /**
     * Lấy info theo peerId — pattern dùng cho mobile route
     * {@code /chat/:peerId/info}. Tạo conversation nếu chưa có (giống
     * {@code DmService.getOrCreateDmConversation}). Refactor có thể đẩy lookup
     * này về DmService nếu cần dùng chung, hiện inline cho gọn.
     */
    @Transactional(readOnly = true)
    public ConversationInfoDtos.ConversationInfoDto getInfoByPeer(String viewerId, String peerId) {
        if (viewerId.equals(peerId)) {
            throw ApiException.badRequest("INVALID_PEER", "Cannot view info of yourself");
        }
        userRepo.findById(peerId).orElseThrow(() -> ApiException.notFound("Peer not found"));
        var dmKey = ChannelNames.dmKey(viewerId, peerId);
        var conversation = conversationRepo.findByDmKey(dmKey).orElse(null);
        if (conversation == null) {
            // Chưa có conversation → trả info "rỗng" (counters=0), peer info từ users.
            var u = userRepo.findById(peerId).orElseThrow();
            var peer = new ConversationInfoDtos.PeerDto(
                    u.id(), u.username(), u.displayName(),
                    AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER, u.avatarBaseKey(), u.avatarMime(), props.publicBaseUrl()),
                    null, false, null, null, u.isActive());
            return new ConversationInfoDtos.ConversationInfoDto(
                    dmKey, "dm", peer,
                    null, null, null, null, null, false, null,
                    false, null, null, 0L, 0L, 0L);
        }
        return getInfo(viewerId, conversation.getId());
    }

    private ConversationInfoDtos.ConversationInfoDto buildInfo(
            ConversationEntity conv,
            java.util.List<ConversationMemberEntity> members,
            ConversationMemberEntity viewerMember) {

        ConversationInfoDtos.PeerDto peerDto = null;
        // Feature 014 — ROOM specific fields
        String name = null;
        AvatarDto avatar = null;
        Integer memberCount = null;
        String myRole = null;
        String createdBy = null;
        java.util.List<ConversationInfoDtos.RoomMemberDto> topMembers = null;

        if ("dm".equals(conv.getType())) {
            var peerMember = members.stream()
                    .filter(m -> !m.getUserId().equals(viewerMember.getUserId()))
                    .findFirst().orElse(null);
            if (peerMember != null) {
                Long lastReadTs = null;
                if (peerMember.getLastReadMessageId() != null) {
                    lastReadTs = messageRepo.jdbcFindById(peerMember.getLastReadMessageId())
                            .map(m -> m.getCreatedAt().toEpochMilli())
                            .orElse(null);
                }
                final Long finalLastReadTs = lastReadTs;
                var nickOpt = nicknameRepo.findById(new UserNicknameEntity.Key(viewerMember.getUserId(), peerMember.getUserId()));
                String resolvedDisplayName = nickOpt.map(UserNicknameEntity::getNickname).orElse(null);

                peerDto = userRepo.findById(peerMember.getUserId())
                        .map(u -> new ConversationInfoDtos.PeerDto(
                                u.id(), u.username(), resolvedDisplayName != null ? resolvedDisplayName : u.displayName(),
                                AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER, u.avatarBaseKey(), u.avatarMime(), props.publicBaseUrl()),
                                null, false, peerMember.getLastReadMessageId(), finalLastReadTs, u.isActive()))
                        .orElse(null);
            }
        } else if (ConversationEntity.TYPE_ROOM.equals(conv.getType())) {
            // Feature 014 — ROOM: fill metadata + danh sách thành viên.
            name = conv.getName();
            avatar = AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_ROOM, conv.getAvatarBaseKey(), conv.getAvatarMime(), props.publicBaseUrl());
            memberCount = members.size();
            myRole = viewerMember.getRole();
            createdBy = conv.getOwnerId();

            // Sort: admin trước, sau đó joinedAt ASC (lâu nhất lên đầu)
            var sortedMembers = new java.util.ArrayList<>(members);
            sortedMembers.sort((a, b) -> {
                boolean aAdmin = a.isAdmin();
                boolean bAdmin = b.isAdmin();
                if (aAdmin != bAdmin) return aAdmin ? -1 : 1;
                return a.getJoinedAt().compareTo(b.getJoinedAt());
            });
            // Trả ĐỦ thành viên, không cắt 5 người như trước: app bản cũ dựng bộ lọc
            // "Người gửi" của panel tìm kiếm từ field này, cắt thì nhóm đông thiếu người.
            // Trần thực tế là app.room.max-members (100).
            // Avatar ghép của nhóm vẫn chỉ lấy vài người đầu nên giữ nguyên thứ tự.
            var topMembersList = sortedMembers;
            var lastReadMsgIds = topMembersList.stream()
                    .map(ConversationMemberEntity::getLastReadMessageId)
                    .filter(java.util.Objects::nonNull)
                    .toList();
            var messages = messageRepo.jdbcFindAllById(lastReadMsgIds);
            var msgTsMap = messages.stream()
                    .collect(java.util.stream.Collectors.toMap(
                            MessageEntity::getId,
                            m -> m.getCreatedAt().toEpochMilli(),
                            (existing, replacement) -> existing
                    ));

            topMembers = new java.util.ArrayList<>(topMembersList.size());
            var targetIds = topMembersList.stream().map(ConversationMemberEntity::getUserId).toList();
            var nicks = nicknameRepo.findByIdUserIdAndIdTargetIdIn(viewerMember.getUserId(), targetIds);
            var nickMap = new java.util.HashMap<String, String>();
            for (var n : nicks) {
                nickMap.put(n.getTargetId(), n.getNickname());
            }

            // Nạp theo lô thay vì findById từng người (N+1).
            var usersById = userRepo.findAllById(targetIds).stream()
                    .collect(java.util.stream.Collectors.toMap(User::id, u -> u));
            for (var m : topMembersList) {
                var user = usersById.get(m.getUserId());
                if (user == null) continue; // user đã bị xoá
                Long lastReadTs = m.getLastReadMessageId() != null ? msgTsMap.get(m.getLastReadMessageId()) : null;
                String resolvedName = nickMap.getOrDefault(user.id(), user.displayName());
                topMembers.add(new ConversationInfoDtos.RoomMemberDto(
                        user.id(),
                        user.username(),
                        resolvedName,
                        AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER, user.avatarBaseKey(), user.avatarMime(), props.publicBaseUrl()),
                        m.getRole(),
                        m.getJoinedAt(),
                        m.getLastReadMessageId(),
                        lastReadTs,
                        user.isActive()));
            }
        }

        // Cùng mốc với danh sách kho: lệch nhau thì panel hiện "Xem tất cả" + số
        // đếm của phần lịch sử viewer không còn thấy, bấm vào lại ra kho rỗng.
        Instant visibleFrom = historyVisibility.visibleFromIncludingClearedHistory(viewerMember);
        var mediaCount = countMessages(viewerMember, visibleFrom,
                "content_type IN ('" + MessageContentType.IMAGE + "','" + MessageContentType.VIDEO + "') AND coalesce(metadata->>'attachment_mime', '') != 'image/gif' AND coalesce(metadata->>'attachment_name', '') NOT ILIKE '%.gif' AND coalesce(metadata->>'attachment_url', '') NOT ILIKE '%.gif'");
        var fileCount = countMessages(viewerMember, visibleFrom,
                "content_type = '" + MessageContentType.FILE + "'");
        var linkCount = countMessages(viewerMember, visibleFrom,
                "has_url = TRUE");

        boolean amIOwner = createdBy != null
                && createdBy.equals(viewerMember.getUserId());

        return new ConversationInfoDtos.ConversationInfoDto(
                conv.getId(),
                conv.getType(),
                peerDto,
                name,
                avatar,
                memberCount,
                myRole,
                createdBy,
                amIOwner,
                topMembers,
                viewerMember.isPinned(),
                viewerMember.getPinnedAt(),
                viewerMember.getMutedUntil(),
                mediaCount,
                fileCount,
                linkCount
        );
    }

    /**
     * Đếm tin của conversation phù hợp filter, loại tin recall + deleted +
     * hide-for-me (theo viewer) và tin từ {@code visibleFrom} trở về trước.
     * Filter là fragment SQL an toàn vì chỉ truyền hằng từ
     * {@link MessageContentType} — không nhận user input.
     */
    private long countMessages(ConversationMemberEntity viewer, Instant visibleFrom,
                               String filterFragment) {
        var sql = """
                SELECT COUNT(*) FROM messages m
                WHERE m.conversation_id = :cid
                  AND m.recalled_at IS NULL
                  AND m.deleted_at IS NULL
                  AND %s
                """.formatted(filterFragment)
                + (visibleFrom == null ? "" : "  AND m.created_at > :visibleFrom\n") + """
                  AND NOT EXISTS (
                      SELECT 1 FROM user_message_hidden h
                      WHERE h.user_id = :viewerId AND h.message_id = m.id
                  )
                """;
        Query query = em.createNativeQuery(sql)
                .setParameter("cid", viewer.getConversationId())
                .setParameter("viewerId", viewer.getUserId());
        if (visibleFrom != null) query.setParameter("visibleFrom", visibleFrom);
        return ((Number) query.getSingleResult()).longValue();
    }
}
