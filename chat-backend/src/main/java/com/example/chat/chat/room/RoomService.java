package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.room.settings.RoomSettingsService;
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
 * Feature 014 — Vòng đời nhóm: tạo nhóm, đọc info, đổi tên, giải tán.
 *
 * <p>Theo BE-01, quản lý thành viên tách sang {@link RoomMembershipService} và
 * gửi/đọc tin tách sang {@link RoomMessageService}. Nạp-room + authz dùng chung
 * {@link RoomAccessGuard}; serialize DTO dùng {@link RoomDtoMapper}.
 */
@Service
public class RoomService {

    private final int minMembersTotal;
    private final int maxMembersTotal;

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final MessageRepository messageRepo;
    private final OutboxService outboxService;
    private final RoomAccessGuard accessGuard;
    private final RoomDtoMapper roomMapper;
    private final RoomSettingsService roomSettingsService;
    private final RoomDissolveCleanup dissolveCleanup;
    private final RoomAutoNameService autoNameService;

    public RoomService(ConversationRepository conversationRepo,
                       ConversationMemberRepository memberRepo,
                       UserRepository userRepo,
                       MessageRepository messageRepo,
                       OutboxService outboxService,
                       RoomAccessGuard accessGuard,
                       RoomDtoMapper roomMapper,
                       RoomSettingsService roomSettingsService,
                       RoomDissolveCleanup dissolveCleanup,
                       RoomAutoNameService autoNameService,
                       AppProperties appProperties) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.messageRepo = messageRepo;
        this.outboxService = outboxService;
        this.accessGuard = accessGuard;
        this.roomMapper = roomMapper;
        this.roomSettingsService = roomSettingsService;
        this.dissolveCleanup = dissolveCleanup;
        this.autoNameService = autoNameService;

        var roomCfg = appProperties.room() != null ? appProperties.room() : AppProperties.defaultRoom();
        this.minMembersTotal = roomCfg.minMembers();
        this.maxMembersTotal = roomCfg.maxMembers();
    }

    /** FR-001..005 — tạo nhóm mới. */
    @Transactional
    public RoomDtos.RoomDto createRoom(String creatorId, RoomDtos.CreateRoomRequest req) {
        // 1) Idempotency check (FR-004) — nếu cùng clientRoomId + creator đã tạo → trả room cũ.
        if (req.clientRoomId() != null && !req.clientRoomId().isBlank()) {
            var existing = conversationRepo
                    .findByClientRoomIdAndCreator(req.clientRoomId(), creatorId);
            if (existing.isPresent()) {
                return roomMapper.toDto(existing.get(), creatorId);
            }
        }

        // 2) Sanitize + validate memberIds: bỏ trùng, loại creator nếu lẫn vào.
        var distinct = new LinkedHashSet<>(req.memberIds());
        distinct.remove(creatorId); // creator tự thêm với role admin, không lặp lại

        int totalCount = distinct.size() + 1; // +1 cho creator
        if (totalCount < minMembersTotal) {
            throw ApiException.badRequest("INVALID_MEMBER_COUNT",
                    "Nhóm cần tối thiểu " + minMembersTotal + " thành viên (gồm bạn)");
        }
        if (totalCount > maxMembersTotal) {
            throw ApiException.badRequest("MEMBER_LIMIT_EXCEEDED",
                    "Nhóm tối đa " + maxMembersTotal + " thành viên");
        }

        // 3) Validate mọi memberId tồn tại trong users.
        List<User> users = distinct.stream()
                .map(id -> userRepo.findById(id)
                        .orElseThrow(() -> ApiException.badRequest("INVALID_MEMBER",
                                "User không tồn tại: " + id)))
                .toList();

        // 4) Auto-generate tên nếu rỗng/blank (FR-002): ghép displayName 3 thành viên đầu.
        String resolvedName = req.name();
        boolean nameIsAuto = resolvedName == null || resolvedName.isBlank();
        if (nameIsAuto) {
            resolvedName = autoNameService.generateForNewRoom(creatorId, users);
        }

        // 5) Persist transactional: conversation + members.
        var room = persistRoom(creatorId, resolvedName, nameIsAuto, distinct, req.clientRoomId());

        // Feature 029 — hàng cấu hình mặc định. Idempotent, và đường đọc vẫn trả
        // mặc định khi thiếu hàng, nên bước này lỡ cũng không làm nhóm chết.
        roomSettingsService.createDefaultsIfAbsent(room.getId());

        // 6) Publish system event tới mỗi member (FR-005) — fire and forget.
        publishRoomJoined(room.getId(), distinct);
        publishRoomJoined(room.getId(), List.of(creatorId));

        return roomMapper.toDto(room, creatorId);
    }

    @Transactional
    protected ConversationEntity persistRoom(String creatorId, String name, boolean nameIsAuto,
                                             java.util.Collection<String> otherMemberIds,
                                             String clientRoomId) {
        var now = Instant.now();
        var room = new ConversationEntity(
                "c_" + UlidCreator.nextUlid(),
                ConversationEntity.TYPE_ROOM,
                null,        // dmKey null cho room
                name,
                creatorId,
                now);
        room.setNameIsAuto(nameIsAuto);
        room.setClientRoomId(clientRoomId);
        conversationRepo.save(room);

        // Creator = admin
        memberRepo.save(new ConversationMemberEntity(
                room.getId(), creatorId, ConversationMemberEntity.ROLE_ADMIN, now));
        // Others = member
        for (var memberId : otherMemberIds) {
            memberRepo.save(new ConversationMemberEntity(
                    room.getId(), memberId, ConversationMemberEntity.ROLE_MEMBER, now));
        }

        // Feature 014 — Tin sự kiện hệ thống "Nhóm đã được tạo". content_type
        // = SYSTEM (không phải TEXT) → FE render pill centered xám giữa khung
        // chat, không phải bubble cá nhân. Có 2 lý do tồn tại:
        // (1) query listRoomsForUser dùng INNER JOIN LATERAL messages — nếu room
        //     không có tin nào → bị loại khỏi conversations list (giống DM).
        // (2) Khi member mở chat, họ thấy ngay marker biến cố tạo nhóm.
        // sender_id = creator để JOIN với users tìm displayName cho preview.
        var welcomeMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                room.getId(),
                creatorId,
                null,                                  // không có clientMessageId
                com.example.chat.chat.message.MessageContentType.SYSTEM,
                "Nhóm đã được tạo",
                now);
        messageRepo.jdbcSave(welcomeMsg);

        return room;
    }

    /** FR-019 — Lấy thông tin room (caller phải là member). */
    public RoomDtos.RoomDto getRoom(String callerId, String roomId) {
        var room = accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyMembership(callerId, roomId);
        return roomMapper.toDto(room, callerId);
    }

    /**
     * FR-016 — Đổi tên nhóm. Avatar đã chuyển sang {@code POST /api/rooms/{id}/avatar}.
     *
     * <p>Feature 029: ai được đổi tuỳ cờ {@code allowMemberEditProfile} thay vì
     * cứng "chỉ quản trị viên". Mặc định của cờ là tắt nên hành vi giữ nguyên
     * cho tới khi trưởng nhóm chủ động nới ra (FR-002).
     */
    @Transactional
    public RoomDtos.RoomDto updateRoom(
            String callerId, String roomId, RoomDtos.UpdateRoomRequest req) {
        var room = accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyPermission(callerId, roomId, RoomPermission.EDIT_ROOM_PROFILE);

        boolean changed = false;
        if (req.name() != null) {
            var name = req.name().trim();
            if (name.isEmpty()) {
                throw ApiException.badRequest("INVALID_NAME",
                        "Tên nhóm không được rỗng");
            }
            if (name.length() > 100) {
                throw ApiException.badRequest("INVALID_NAME",
                        "Tên nhóm tối đa 100 ký tự");
            }
            room.setName(name);
            // Đặt tên tay là dứt khoát: từ giờ thành viên đổi tên hiển thị không
            // còn ghi đè tên nhóm nữa.
            room.setNameIsAuto(false);
            changed = true;
        }
        if (changed) {
            conversationRepo.save(room);
            publishFireAndForget(ChannelNames.room(roomId), Map.of(
                    "type", "room.updated",
                    "roomId", roomId,
                    "name", room.getName() == null ? "" : room.getName(),
                    "at", Instant.now().toEpochMilli()));
        }
        return roomMapper.toDto(room, callerId);
    }

    /**
     * FR-017 — Trưởng nhóm giải tán nhóm: nhóm biến mất khỏi danh sách của mọi
     * thành viên và nội dung bên trong bị xoá. Không có đường hoàn tác từ ứng dụng.
     *
     * <p>Chỉ TRƯỞNG nhóm, không phải mọi quản trị viên (phó nhóm nhận 403
     * {@code NOT_ROOM_OWNER}) — thống nhất với luật "trưởng nhóm phải chuyển quyền
     * trước khi rời": quyền định đoạt vòng đời nhóm nằm ở đúng một người.
     *
     * <p>Xoá mềm hội thoại, không xoá cứng: mọi đường đọc đều lọc
     * {@code deleted_at}, nên với người dùng nhóm đã biến mất, còn dữ liệu vẫn
     * khôi phục được từ cơ sở dữ liệu nếu giải tán do nhầm.
     */
    @Transactional
    public void dissolveRoom(String callerId, String roomId) {
        var room = accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyOwner(callerId, room);

        // Đọc danh sách thành viên TRƯỚC khi xoá — sau đó vẫn còn dòng thành viên,
        // nhưng đọc sớm để danh sách người được báo tin gắn với trạng thái lúc giải tán.
        var memberIds = memberRepo.findByConversationId(roomId).stream()
                .map(ConversationMemberEntity::getUserId)
                .toList();

        var dissolvedAt = Instant.now();
        room.setDeletedAt(dissolvedAt);
        conversationRepo.save(room);
        dissolveCleanup.purge(roomId, dissolvedAt);

        publishRoomDissolved(roomId, memberIds, dissolvedAt);
    }

    /**
     * Báo tin giải tán trên HAI đường, chủ ý trùng lặp:
     * <ul>
     *   <li>kênh nhóm — thành viên đang mở nhóm bị đẩy ra ngay lập tức;</li>
     *   <li>kênh cá nhân {@code system:<userId>} của từng thành viên — người chỉ
     *       đang ở danh sách hội thoại vẫn thấy nhóm biến mất, kể cả khi thiết bị
     *       của họ chưa kịp đăng ký kênh nhóm.</li>
     * </ul>
     * Client khử trùng bằng cách nạp lại danh sách hội thoại từ REST nên nhận hai
     * lần cũng chỉ dẫn tới một lần đồng bộ.
     */
    private void publishRoomDissolved(String roomId, List<String> memberIds, Instant at) {
        var payload = Map.of(
                "type", "room.deleted",
                "roomId", roomId,
                "at", at.toEpochMilli());
        publishFireAndForget(ChannelNames.room(roomId), payload);
        for (var memberId : memberIds) {
            publishFireAndForget("system:" + memberId, payload);
        }
    }

    /** Fire-and-forget publish — ghi sự kiện vào outbox table để gửi bất đồng bộ. */
    private void publishFireAndForget(String channel, Map<String, ?> payload) {
        outboxService.saveEvent(channel, payload);
    }

    /** Publish `room.joined` event tới personal channel của từng userId — fire and forget. */
    private void publishRoomJoined(String roomId, java.util.Collection<String> userIds) {
        for (var userId : userIds) {
            var channel = "system:" + userId;
            var payload = Map.of(
                    "type", "room.joined",
                    "roomId", roomId,
                    "at", Instant.now().toEpochMilli());
            publishFireAndForget(channel, payload);
        }
    }
}
