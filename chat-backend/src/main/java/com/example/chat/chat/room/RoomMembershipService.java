package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.UserNicknameRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MentionUtils;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.room.joinrequest.RoomJoinRequestService;
import com.example.chat.chat.room.settings.RoomSettingsReader;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.config.AppProperties;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

/**
 * Feature 014 — US2: quản lý thành viên nhóm và admin actions.
 * Tách khỏi {@link RoomService} (vốn chỉ còn vòng đời nhóm) theo BE-01.
 * Authz dùng chung {@link RoomAccessGuard}; serialize dùng {@link RoomDtoMapper}.
 */
@Service
public class RoomMembershipService {

    /** Feature 037 — sau khi bỏ qua người bị chặn/khoá thì không còn ai để thêm. */
    static final String MEMBER_NOT_ADDABLE = "MEMBER_NOT_ADDABLE";

    private final int maxMembersTotal;

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final MessageRepository messageRepo;
    private final MessageService messageService;
    private final UserNicknameRepository nicknameRepo;
    private final OutboxService outboxService;
    private final RoomAccessGuard accessGuard;
    private final RoomDtoMapper roomMapper;
    private final com.example.chat.chat.call.CallLifecycleService callLifecycleService;
    private final RoomBlockedUserRepository blockedUserRepo;
    private final RoomAutoNameService autoNameService;
    private final RoomMemberAdmission memberAdmission;
    private final RoomJoinRequestService joinRequestService;
    private final RoomSettingsReader settingsReader;
    private final RoomChannelEviction channelEviction;

    public RoomMembershipService(ConversationRepository conversationRepo,
                                 ConversationMemberRepository memberRepo,
                                 UserRepository userRepo,
                                 MessageRepository messageRepo,
                                 MessageService messageService,
                                 UserNicknameRepository nicknameRepo,
                                 OutboxService outboxService,
                                 RoomAccessGuard accessGuard,
                                 RoomDtoMapper roomMapper,
                                 com.example.chat.chat.call.CallLifecycleService callLifecycleService,
                                 RoomBlockedUserRepository blockedUserRepo,
                                 RoomAutoNameService autoNameService,
                                 RoomMemberAdmission memberAdmission,
                                 RoomJoinRequestService joinRequestService,
                                 RoomSettingsReader settingsReader,
                                 RoomChannelEviction channelEviction,
                                 AppProperties appProperties) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.messageRepo = messageRepo;
        this.messageService = messageService;
        this.nicknameRepo = nicknameRepo;
        this.outboxService = outboxService;
        this.accessGuard = accessGuard;
        this.roomMapper = roomMapper;
        this.callLifecycleService = callLifecycleService;
        this.blockedUserRepo = blockedUserRepo;
        this.autoNameService = autoNameService;
        this.memberAdmission = memberAdmission;
        this.joinRequestService = joinRequestService;
        this.settingsReader = settingsReader;
        this.channelEviction = channelEviction;

        var roomCfg = appProperties.room() != null ? appProperties.room() : AppProperties.defaultRoom();
        this.maxMembersTotal = roomCfg.maxMembers();
    }

    /** FR-019 — Danh sách thành viên (caller phải là member). */
    public List<RoomDtos.RoomMemberDto> listMembers(String callerId, String roomId) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyMembership(callerId, roomId);

        var members = memberRepo.findByConversationId(roomId);
        var lastReadMsgIds = members.stream()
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

        // Batch load users để tránh N+1 (trước đây findById từng member trong vòng lặp map).
        var memberUserIds = members.stream()
                .map(ConversationMemberEntity::getUserId)
                .toList();
        var userMap = userRepo.findAllById(memberUserIds).stream()
                .collect(java.util.stream.Collectors.toMap(User::id, u -> u));

        var targetIds = members.stream().map(ConversationMemberEntity::getUserId).toList();
        var nicks = nicknameRepo.findByIdUserIdAndIdTargetIdIn(callerId, targetIds);
        var nickMap = new java.util.HashMap<String, String>();
        for (var n : nicks) {
            nickMap.put(n.getTargetId(), n.getNickname());
        }

        return members.stream()
                .sorted((a, b) -> {
                    // Admin trước, sau đó theo joined_at ASC
                    boolean aAdmin = a.isAdmin();
                    boolean bAdmin = b.isAdmin();
                    if (aAdmin != bAdmin) return aAdmin ? -1 : 1;
                    return a.getJoinedAt().compareTo(b.getJoinedAt());
                })
                .map(m -> {
                    var user = userMap.get(m.getUserId());
                    if (user == null) return null; // user đã bị xoá khỏi system
                    Long lastReadTs = m.getLastReadMessageId() != null ? msgTsMap.get(m.getLastReadMessageId()) : null;
                    String resolvedName = nickMap.getOrDefault(user.id(), user.displayName());
                    return new RoomDtos.RoomMemberDto(
                            user.id(),
                            user.username(),
                            resolvedName,
                            roomMapper.buildUserAvatar(user),
                            m.getRole(),
                            m.getJoinedAt(),
                            m.getLastReadMessageId(),
                            lastReadTs,
                            user.isActive());
                })
                .filter(java.util.Objects::nonNull)
                .toList();
    }

    /**
     * FR-011 (014) + FR-007/FR-008 (037) — Thêm người vào nhóm.
     *
     * <p>Mọi thành viên gọi được. Trưởng/phó nhóm, hoặc thành viên thường khi cờ
     * phê duyệt tắt → vào thẳng; thành viên thường khi cờ bật → vào hàng chờ.
     * Vai trò và cờ đọc tại lúc gọi nên đổi công tắc giữa chừng cho kết quả theo
     * trạng thái mới nhất (research.md QĐ-5).
     */
    @Transactional
    public RoomDtos.AddMembersResultDto addMembers(
            String callerId, String roomId, RoomDtos.AddMembersRequest req) {
        accessGuard.loadActiveRoomForMembershipChange(roomId);
        accessGuard.verifyMembership(callerId, roomId);
        boolean callerIsAdmin = isAdmin(callerId, roomId);

        var newcomers = loadNewcomers(roomId, req.memberIds());
        var skipped = callerIsAdmin ? List.<User>of() : findUnaddableByMember(roomId, newcomers);
        var addable = newcomers.stream().filter(user -> !skipped.contains(user)).toList();
        if (addable.isEmpty()) {
            throw ApiException.badRequest(MEMBER_NOT_ADDABLE,
                    "Không thể thêm những người đã chọn vào nhóm");
        }

        var skippedIds = skipped.stream().map(User::id).toList();
        if (callerIsAdmin || !settingsReader.read(roomId).isRequireMemberApproval()) {
            return new RoomDtos.AddMembersResultDto(
                    admitDirectly(callerId, roomId, addable), List.of(), skippedIds);
        }
        return new RoomDtos.AddMembersResultDto(
                List.of(), joinRequestService.submit(roomId, callerId, addable), skippedIds);
    }

    private boolean isAdmin(String userId, String roomId) {
        return memberRepo.findById(new ConversationMemberEntity.Key(roomId, userId))
                .map(ConversationMemberEntity::isAdmin)
                .orElse(false);
    }

    /**
     * Bỏ trùng, loại người đã là thành viên, kiểm tồn tại. Giữ thứ tự người gọi
     * gửi lên để tin hệ thống liệt kê đúng thứ tự đã chọn.
     */
    private List<User> loadNewcomers(String roomId, List<String> requestedIds) {
        var existingIds = memberRepo.findByConversationId(roomId).stream()
                .map(ConversationMemberEntity::getUserId)
                .collect(java.util.stream.Collectors.toSet());
        var newIds = new LinkedHashSet<>(requestedIds);
        newIds.removeAll(existingIds);
        if (newIds.isEmpty()) {
            throw ApiException.badRequest("MEMBER_ALREADY_EXISTS",
                    "Tất cả user đã là thành viên nhóm");
        }
        // Batch load (tránh N+1): dùng lại cho kiểm tồn tại, DTO trả về và tin hệ thống.
        var usersById = userRepo.findAllById(newIds).stream()
                .collect(java.util.stream.Collectors.toMap(User::id, u -> u));
        for (var id : newIds) {
            if (!usersById.containsKey(id)) {
                throw ApiException.badRequest("INVALID_MEMBER", "User không tồn tại: " + id);
            }
        }
        return newIds.stream().map(usersById::get).toList();
    }

    /**
     * FR-017, FR-020 — Người thành viên thường KHÔNG được đưa vào: bị chặn khỏi
     * nhóm, hoặc tài khoản đã khoá. Bị bỏ qua thay vì làm hỏng cả lô: báo lỗi cả
     * lô thì chỉ cần bỏ bớt từng người là dò ra ai bị chặn (research.md QĐ-5).
     * Trưởng/phó nhóm không qua bước này — thêm người bị chặn là bỏ chặn.
     */
    private List<User> findUnaddableByMember(String roomId, List<User> newcomers) {
        var blockedIds = blockedUserRepo.findByIdConversationId(roomId).stream()
                .map(RoomBlockedUserEntity::getUserId)
                .collect(java.util.stream.Collectors.toSet());
        return newcomers.stream()
                .filter(user -> blockedIds.contains(user.id()) || !user.isActive())
                .toList();
    }

    private List<RoomDtos.RoomMemberDto> admitDirectly(String callerId, String roomId,
                                                      List<User> users) {
        int totalAfter = memberRepo.findByConversationId(roomId).size() + users.size();
        if (totalAfter > maxMembersTotal) {
            throw ApiException.badRequest("MEMBER_LIMIT_EXCEEDED",
                    "Nhóm tối đa " + maxMembersTotal + " thành viên");
        }
        // Tên người được lưu dạng tham chiếu `<@userId>` chứ không ghép sẵn: tin
        // hệ thống sống mãi trong lịch sử nhóm, ghép tên vào là đóng băng tên tại
        // thời điểm đó. Server dịch tham chiếu sang tên hiện tại ở đường đọc
        // (MessageService.buildPayload) — xem MentionUtils.
        var addedRefs = users.stream()
                .map(user -> MentionUtils.reference(user.id()))
                .collect(java.util.stream.Collectors.joining(", "));
        return memberAdmission.admit(roomId, callerId, users,
                MentionUtils.reference(callerId) + " đã thêm " + addedRefs);
    }

    /** FR-012 — Admin kick thành viên. */
    @Transactional
    public void kickMember(String callerId, String roomId, String targetUserId) {
        var room = accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);
        if (callerId.equals(targetUserId)) {
            throw ApiException.badRequest("SELF_KICK_FORBIDDEN",
                    "Không thể tự kick — dùng 'Rời nhóm' thay thế");
        }
        verifyCanActOn(room, callerId, targetUserId, MemberAction.KICK);
        var key = new ConversationMemberEntity.Key(roomId, targetUserId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.notFound("Member not found");
        }
        memberRepo.deleteById(key);
        channelEviction.evictAfterCommit(roomId, targetUserId);

        var now = Instant.now();
        publishFireAndForget(ChannelNames.room(roomId), Map.of(
                "type", "room.member_removed",
                "roomId", roomId,
                "userId", targetUserId,
                "reason", "kicked",
                "at", now.toEpochMilli()));
        publishFireAndForget("system:" + targetUserId, Map.of(
                "type", "room.kicked",
                "roomId", roomId,
                "at", now.toEpochMilli()));

        // Feature 017 (FR-018) — đang trong cuộc gọi của phòng thì văng khỏi cuộc gọi.
        callLifecycleService.removeFromActiveCall(targetUserId, roomId);

        autoNameService.refreshAfterMembershipChange(roomId);
    }

    /** FR-013 — Admin đổi vai trò thành viên (admin ↔ member). */
    @Transactional
    public RoomDtos.RoomMemberDto changeRole(
            String callerId, String roomId, String targetUserId,
            RoomDtos.ChangeRoleRequest req) {
        var room = accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        var newRole = req.role();
        if (!ConversationMemberEntity.ROLE_ADMIN.equals(newRole)
                && !ConversationMemberEntity.ROLE_MEMBER.equals(newRole)) {
            throw ApiException.badRequest("INVALID_ROLE",
                    "Role chỉ chấp nhận 'admin' hoặc 'member'");
        }
        verifyCanActOn(room, callerId, targetUserId, MemberAction.CHANGE_ROLE);
        var key = new ConversationMemberEntity.Key(roomId, targetUserId);
        var target = memberRepo.findById(key)
                .orElseThrow(() -> ApiException.notFound("Member not found"));

        // Reject demote chính mình nếu là admin cuối (FR-014 phòng ngừa).
        if (callerId.equals(targetUserId)
                && target.isAdmin()
                && ConversationMemberEntity.ROLE_MEMBER.equals(newRole)) {
            long adminCount = memberRepo.findByConversationId(roomId).stream()
                    .filter(ConversationMemberEntity::isAdmin).count();
            if (adminCount <= 1) {
                throw ApiException.badRequest("LAST_ADMIN_PROTECTED",
                        "Không thể hạ chính mình khi là admin duy nhất");
            }
        }
        target.setRole(newRole);
        memberRepo.save(target);

        publishFireAndForget(ChannelNames.room(roomId), Map.of(
                "type", "room.member_role_changed",
                "roomId", roomId,
                "userId", targetUserId,
                "role", newRole,
                "at", Instant.now().toEpochMilli()));

        var user = userRepo.findById(targetUserId).orElseThrow();
        Long lastReadTs = null;
        if (target.getLastReadMessageId() != null) {
            lastReadTs = messageRepo.jdbcFindById(target.getLastReadMessageId())
                    .map(m -> m.getCreatedAt().toEpochMilli())
                    .orElse(null);
        }
        return new RoomDtos.RoomMemberDto(
                user.id(), user.username(), user.displayName(),
                roomMapper.buildUserAvatar(user),
                newRole, target.getJoinedAt(),
                target.getLastReadMessageId(),
                lastReadTs,
                user.isActive());
    }

    /**
     * Feature 014 Option A — Owner chuyển quyền trưởng nhóm cho member
     * khác. Sau khi transfer, owner cũ vẫn ở trong nhóm với role=admin
     * (Phó nhóm); user mới được set role=admin nếu chưa.
     */
    @Transactional
    public RoomDtos.RoomDto transferOwnership(
            String callerId, String roomId,
            RoomDtos.TransferOwnershipRequest req) {
        var room = accessGuard.loadActiveRoom(roomId);
        if (!callerId.equals(room.getOwnerId())) {
            throw ApiException.forbidden("NOT_OWNER",
                    "Chỉ trưởng nhóm được chuyển quyền");
        }
        var newOwnerId = req.newOwnerId();
        if (newOwnerId == null || newOwnerId.isBlank()) {
            throw ApiException.badRequest("INVALID_NEW_OWNER",
                    "newOwnerId không hợp lệ");
        }
        if (newOwnerId.equals(callerId)) {
            throw ApiException.badRequest("INVALID_NEW_OWNER",
                    "Không thể chuyển quyền cho chính bạn");
        }
        var newOwnerKey = new ConversationMemberEntity.Key(roomId, newOwnerId);
        var newOwner = memberRepo.findById(newOwnerKey).orElseThrow(() ->
                ApiException.badRequest("INVALID_NEW_OWNER",
                        "User không phải thành viên nhóm"));

        // Transfer ownership + promote new owner to admin (idempotent nếu đã admin).
        room.setOwnerId(newOwnerId);
        conversationRepo.save(room);
        if (!newOwner.isAdmin()) {
            newOwner.setRole(ConversationMemberEntity.ROLE_ADMIN);
            memberRepo.save(newOwner);
        }

        publishFireAndForget(ChannelNames.room(roomId), Map.of(
                "type", "room.owner_transferred",
                "roomId", roomId,
                "oldOwnerId", callerId,
                "newOwnerId", newOwnerId,
                "at", Instant.now().toEpochMilli()));

        return roomMapper.toDto(room, callerId);
    }

    /** FR-015 — Member tự rời nhóm; FR-014 auto-promote admin cuối.
     *  Feature 014 Option A — Owner KHÔNG được rời trực tiếp, phải transfer trước. */
    @Transactional
    public void leaveRoom(String callerId, String roomId) {
        var room = accessGuard.loadActiveRoom(roomId);
        var key = new ConversationMemberEntity.Key(roomId, callerId);
        var caller = memberRepo.findById(key).orElseThrow(() ->
                ApiException.forbidden("NOT_A_MEMBER",
                        "Bạn không phải thành viên của nhóm này"));

        // Feature 014 Option A — Owner phải chuyển quyền trước khi rời.
        if (callerId.equals(room.getOwnerId())) {
            throw ApiException.badRequest("OWNER_MUST_TRANSFER_FIRST",
                    "Trưởng nhóm phải chuyển quyền cho thành viên khác trước khi rời nhóm");
        }

        // (1) Nếu caller là admin DUY NHẤT và còn ≥2 member → auto-promote
        //     member có joined_at cũ nhất.
        if (caller.isAdmin()) {
            var allMembers = memberRepo.findByConversationId(roomId);
            long adminCount = allMembers.stream()
                    .filter(ConversationMemberEntity::isAdmin).count();
            if (adminCount == 1 && allMembers.size() >= 2) {
                var oldestNonCaller = allMembers.stream()
                        .filter(m -> !m.getUserId().equals(callerId))
                        .filter(m -> !m.isAdmin())
                        .min(java.util.Comparator.comparing(
                                ConversationMemberEntity::getJoinedAt))
                        .orElse(null);
                if (oldestNonCaller != null) {
                    oldestNonCaller.setRole(ConversationMemberEntity.ROLE_ADMIN);
                    memberRepo.save(oldestNonCaller);
                    publishFireAndForget(ChannelNames.room(roomId), Map.of(
                            "type", "room.member_role_changed",
                            "roomId", roomId,
                            "userId", oldestNonCaller.getUserId(),
                            "role", ConversationMemberEntity.ROLE_ADMIN,
                            "reason", "auto_promote",
                            "at", Instant.now().toEpochMilli()));
                }
            }
        }

        // (2) Delete caller
        memberRepo.deleteById(key);
        channelEviction.evictAfterCommit(roomId, callerId);

        // (3) Nếu room còn 0 member → soft-delete (var `room` đã có sẵn ở đầu method)
        var remaining = memberRepo.findByConversationId(roomId);
        if (remaining.isEmpty()) {
            room.setDeletedAt(Instant.now());
            conversationRepo.save(room);
        }

        // (4) Publish member_removed + room.kicked (cá nhân — confirm rời)
        publishFireAndForget(ChannelNames.room(roomId), Map.of(
                "type", "room.member_removed",
                "roomId", roomId,
                "userId", callerId,
                "reason", "left",
                "at", Instant.now().toEpochMilli()));
        publishFireAndForget("system:" + callerId, Map.of(
                "type", "room.left",
                "roomId", roomId,
                "at", Instant.now().toEpochMilli()));

        if (!remaining.isEmpty()) {
            autoNameService.refreshAfterMembershipChange(roomId);
        }
    }

    /** Feature Chặn khỏi nhóm — Admin lấy danh sách bị chặn. */
    public List<RoomDtos.BlockedMemberDto> listBlockedMembers(String callerId, String roomId) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        var blockedEntities = blockedUserRepo.findByIdConversationId(roomId);
        if (blockedEntities.isEmpty()) {
            return List.of();
        }

        var allUserIds = new java.util.HashSet<String>();
        for (var b : blockedEntities) {
            allUserIds.add(b.getUserId());
            allUserIds.add(b.getBlockedBy());
        }
        var userMap = userRepo.findAllById(allUserIds).stream()
                .collect(java.util.stream.Collectors.toMap(User::id, u -> u));

        return blockedEntities.stream()
                .sorted((a, b) -> b.getBlockedAt().compareTo(a.getBlockedAt()))
                .map(b -> {
                    var targetUser = userMap.get(b.getUserId());
                    if (targetUser == null) return null;
                    var blockerUser = userMap.get(b.getBlockedBy());
                    String blockerName = blockerUser != null ? blockerUser.displayName() : b.getBlockedBy();
                    return new RoomDtos.BlockedMemberDto(
                            targetUser.id(),
                            targetUser.username(),
                            targetUser.displayName(),
                            roomMapper.buildUserAvatar(targetUser),
                            b.getBlockedBy(),
                            blockerName,
                            b.getBlockedAt());
                })
                .filter(java.util.Objects::nonNull)
                .toList();
    }

    /** Feature Chặn khỏi nhóm — Admin chặn người dùng khỏi nhóm. */
    @Transactional
    public void blockMember(String callerId, String roomId, String targetUserId) {
        var room = accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        if (callerId.equals(targetUserId)) {
            throw ApiException.badRequest("CANNOT_BLOCK_SELF", "Không thể tự chặn chính mình");
        }
        verifyCanActOn(room, callerId, targetUserId, MemberAction.BLOCK);

        var key = new ConversationMemberEntity.Key(roomId, targetUserId);
        var memberOpt = memberRepo.findById(key);
        if (memberOpt.isPresent()) {
            memberRepo.deleteById(key);
            channelEviction.evictAfterCommit(roomId, targetUserId);
            callLifecycleService.removeFromActiveCall(targetUserId, roomId);

            var now = Instant.now();
            publishFireAndForget(ChannelNames.room(roomId), Map.of(
                    "type", "room.member_removed",
                    "roomId", roomId,
                    "userId", targetUserId,
                    "reason", "blocked",
                    "at", now.toEpochMilli()));
            publishFireAndForget("system:" + targetUserId, Map.of(
                    "type", "room.kicked",
                    "roomId", roomId,
                    "reason", "blocked",
                    "at", now.toEpochMilli()));
        }

        var now = Instant.now();
        blockedUserRepo.save(new RoomBlockedUserEntity(roomId, targetUserId, callerId, now));
        // Feature 037 (FR-018) — người bị chặn không còn gì để chờ duyệt.
        joinRequestService.cancelFor(roomId, targetUserId);

        // Tin sự kiện hệ thống — tham chiếu `<@userId>` thay vì tên đã ghép, xem
        // ghi chú ở addMembers.
        var admin = userRepo.findById(callerId).orElseThrow();

        var systemMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(), roomId, callerId, null,
                MessageContentType.SYSTEM,
                MentionUtils.reference(callerId) + " đã chặn "
                        + MentionUtils.reference(targetUserId) + " khỏi nhóm", now);
        messageRepo.jdbcSave(systemMsg);

        var roomChannel = ChannelNames.room(roomId);
        var systemPayload = messageService.buildPayload(
                systemMsg, callerId, roomId, List.of(), null, false)
                .withSenderName(admin.displayName());
        outboxService.saveEvent(roomChannel, systemPayload);

        publishFireAndForget(roomChannel, Map.of(
                "type", "room.user_blocked",
                "roomId", roomId,
                "userId", targetUserId,
                "blockedBy", callerId,
                "at", now.toEpochMilli()));

        autoNameService.refreshAfterMembershipChange(roomId);
    }

    /** Feature Chặn khỏi nhóm — Admin bỏ chặn người dùng. */
    @Transactional
    public void unblockMember(String callerId, String roomId, String targetUserId) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        blockedUserRepo.deleteByIdConversationIdAndIdUserId(roomId, targetUserId);

        var now = Instant.now();
        publishFireAndForget(ChannelNames.room(roomId), Map.of(
                "type", "room.user_unblocked",
                "roomId", roomId,
                "userId", targetUserId,
                "at", now.toEpochMilli()));
    }

    /**
     * Luật chung khi trưởng/phó nhóm tác động lên người khác: trưởng nhóm là bất khả
     * xâm phạm, và chỉ trưởng nhóm mới tác động được lên phó nhóm khác.
     *
     * <p>Trước đây chỉ đường chặn có luật này. Phó nhóm vẫn kick hay hạ quyền được
     * trưởng nhóm; kick xong thì {@code created_by} trỏ tới người ngoài nhóm và
     * không còn ai giải tán hay chuyển quyền nhóm được nữa (SEC-09).
     */
    private void verifyCanActOn(ConversationEntity room, String callerId, String targetUserId,
                                MemberAction action) {
        if (targetUserId.equals(room.getOwnerId())) {
            throw ApiException.badRequest(action.ownerCode, action.ownerMessage);
        }
        if (callerId.equals(room.getOwnerId()) || callerId.equals(targetUserId)) {
            return;
        }
        boolean targetIsAdmin = memberRepo
                .findById(new ConversationMemberEntity.Key(room.getId(), targetUserId))
                .map(ConversationMemberEntity::isAdmin)
                .orElse(false);
        if (targetIsAdmin) {
            throw ApiException.forbidden(action.adminCode, action.adminMessage);
        }
    }

    /** Các thao tác chịu luật {@link #verifyCanActOn}, kèm mã lỗi riêng để client phân biệt. */
    private enum MemberAction {
        KICK("CANNOT_KICK_OWNER", "Không thể mời trưởng nhóm ra khỏi nhóm",
                "ADMIN_CANNOT_KICK_ADMIN", "Phó nhóm không thể mời phó nhóm khác ra khỏi nhóm"),
        BLOCK("CANNOT_BLOCK_OWNER", "Không thể chặn trưởng nhóm",
                "ADMIN_CANNOT_BLOCK_ADMIN", "Phó nhóm không thể chặn quản trị viên khác"),
        CHANGE_ROLE("CANNOT_CHANGE_OWNER_ROLE",
                "Muốn thôi làm trưởng nhóm, hãy chuyển quyền trưởng nhóm cho người khác",
                "ADMIN_CANNOT_CHANGE_ADMIN_ROLE", "Phó nhóm không thể đổi vai trò của phó nhóm khác");

        private final String ownerCode;
        private final String ownerMessage;
        private final String adminCode;
        private final String adminMessage;

        MemberAction(String ownerCode, String ownerMessage, String adminCode, String adminMessage) {
            this.ownerCode = ownerCode;
            this.ownerMessage = ownerMessage;
            this.adminCode = adminCode;
            this.adminMessage = adminMessage;
        }
    }

    /** Fire-and-forget publish — ghi sự kiện vào outbox table để gửi bất đồng bộ. */
    private void publishFireAndForget(String channel, Map<String, ?> payload) {
        outboxService.saveEvent(channel, payload);
    }
}

