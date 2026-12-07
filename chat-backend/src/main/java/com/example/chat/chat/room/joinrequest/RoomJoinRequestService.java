package com.example.chat.chat.room.joinrequest;

import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MentionUtils;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.RoomDtoMapper;
import com.example.chat.chat.room.RoomDtos;
import com.example.chat.chat.room.RoomMemberAdmission;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.common.realtime.RealtimeEvents;
import com.example.chat.config.AppProperties;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Feature 037 — Hàng chờ duyệt thành viên mới của một nhóm.
 *
 * <p>Ai được <b>tạo</b> yêu cầu do {@code RoomMembershipService} quyết (theo vai
 * trò người thêm và cờ phê duyệt); lớp này chỉ nhận danh sách đã lọc. Duyệt đi
 * qua {@link RoomMemberAdmission} — cùng đường với thêm thẳng.
 *
 * <p>Chống xử lý trùng: duyệt/từ chối đều bắt đầu bằng một DELETE đếm hàng; hai
 * quản trị viên bấm cùng lúc thì người sau thấy 0 hàng và nhận 409
 * (research.md QĐ-7).
 */
@Service
public class RoomJoinRequestService {

    static final String ALREADY_HANDLED = "JOIN_REQUEST_ALREADY_HANDLED";
    static final String ACCOUNT_INACTIVE = "ACCOUNT_INACTIVE";
    static final String MEMBER_LIMIT_EXCEEDED = "MEMBER_LIMIT_EXCEEDED";

    private final int maxMembersTotal;

    private final RoomJoinRequestRepository requestRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final RoomAccessGuard accessGuard;
    private final RoomMemberAdmission memberAdmission;
    private final RoomDtoMapper roomMapper;
    private final OutboxService outboxService;

    public RoomJoinRequestService(RoomJoinRequestRepository requestRepo,
                                  ConversationMemberRepository memberRepo,
                                  UserRepository userRepo,
                                  RoomAccessGuard accessGuard,
                                  RoomMemberAdmission memberAdmission,
                                  RoomDtoMapper roomMapper,
                                  OutboxService outboxService,
                                  AppProperties appProperties) {
        this.requestRepo = requestRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.accessGuard = accessGuard;
        this.memberAdmission = memberAdmission;
        this.roomMapper = roomMapper;
        this.outboxService = outboxService;

        var roomCfg = appProperties.room() != null ? appProperties.room() : AppProperties.defaultRoom();
        this.maxMembersTotal = roomCfg.maxMembers();
    }

    /**
     * Đưa {@code users} vào hàng chờ. Người đã đang chờ giữ nguyên yêu cầu gốc
     * (FR-016) nhưng vẫn được tính là "đang chờ" trong kết quả.
     *
     * @return userId của mọi người trong {@code users}, theo thứ tự nhận vào
     */
    @Transactional
    public List<String> submit(String roomId, String proposerId, List<User> users) {
        verifyRoomHasSeat(roomId);
        var now = Instant.now();
        var pendingUserIds = new ArrayList<String>();
        for (var user : users) {
            if (requestRepo.insertIfAbsent(roomId, user.id(), proposerId, now) > 0) {
                publish(roomId, RealtimeEvents.joinRequestCreated(roomId, user.id(), proposerId));
            }
            pendingUserIds.add(user.id());
        }
        return pendingUserIds;
    }

    /** Mọi thành viên đọc được — màn thêm thành viên cần biết ai đang chờ (QĐ-8). */
    public List<RoomJoinRequestDtos.JoinRequestDto> list(String callerId, String roomId) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyMembership(callerId, roomId);

        var requests = requestRepo.findByIdConversationIdOrderByRequestedAtAsc(roomId);
        if (requests.isEmpty()) {
            return List.of();
        }
        var usersById = loadUsersOf(requests);
        return requests.stream()
                .map(request -> toDto(request, usersById))
                .filter(Objects::nonNull)
                .toList();
    }

    /** FR-012 — Duyệt: người được đề xuất thành thành viên thường. */
    @Transactional
    public RoomDtos.RoomMemberDto approve(String callerId, String roomId, String userId) {
        accessGuard.loadActiveRoomForMembershipChange(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        var request = requestRepo.findById(new RoomJoinRequestEntity.Key(roomId, userId))
                .orElseThrow(RoomJoinRequestService::alreadyHandled);
        var user = userRepo.findById(userId)
                .filter(User::isActive)
                .orElseThrow(() -> ApiException.badRequest(ACCOUNT_INACTIVE,
                        "Tài khoản này đã bị khoá, không thể duyệt vào nhóm"));
        // Kiểm trước khi xoá: bị từ chối vì nhóm đầy thì yêu cầu phải còn (FR-019).
        verifyRoomHasSeat(roomId);
        if (requestRepo.deleteOne(roomId, userId) == 0) {
            throw alreadyHandled();
        }

        var admitted = memberAdmission.admit(roomId, callerId, List.of(user),
                describeApproval(callerId, userId, request.getRequestedBy()));
        publishResolved(roomId, userId, JoinRequestOutcome.APPROVED);
        return admitted.get(0);
    }

    /** FR-013 — Từ chối: xoá yêu cầu, không ai nhận thông báo, không tin hệ thống. */
    @Transactional
    public void reject(String callerId, String roomId, String userId) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        if (requestRepo.deleteOne(roomId, userId) == 0) {
            throw alreadyHandled();
        }
        publishResolved(roomId, userId, JoinRequestOutcome.REJECTED);
    }

    /** FR-018 — Người bị chặn khỏi nhóm thì yêu cầu đang chờ của họ bị huỷ. */
    @Transactional
    public void cancelFor(String roomId, String userId) {
        if (requestRepo.deleteOne(roomId, userId) > 0) {
            publishResolved(roomId, userId, JoinRequestOutcome.CANCELLED);
        }
    }

    /** Yêu cầu đang chờ không chiếm chỗ; chỉ thành viên thật mới tính (FR-019). */
    private void verifyRoomHasSeat(String roomId) {
        if (memberRepo.findByConversationId(roomId).size() >= maxMembersTotal) {
            throw ApiException.badRequest(MEMBER_LIMIT_EXCEEDED,
                    "Nhóm đã đủ " + maxMembersTotal + " thành viên");
        }
    }

    /** Tham chiếu {@code <@userId>} để tin hệ thống luôn hiện tên hiện tại. */
    private static String describeApproval(String approverId, String userId, String proposerId) {
        var text = MentionUtils.reference(approverId) + " đã duyệt "
                + MentionUtils.reference(userId) + " vào nhóm";
        return proposerId == null
                ? text
                : text + " theo đề xuất của " + MentionUtils.reference(proposerId);
    }

    private Map<String, User> loadUsersOf(List<RoomJoinRequestEntity> requests) {
        var userIds = new HashSet<String>();
        for (var request : requests) {
            userIds.add(request.getUserId());
            if (request.getRequestedBy() != null) {
                userIds.add(request.getRequestedBy());
            }
        }
        return userRepo.findAllById(userIds).stream()
                .collect(Collectors.toMap(User::id, Function.identity()));
    }

    private RoomJoinRequestDtos.JoinRequestDto toDto(RoomJoinRequestEntity request,
                                                    Map<String, User> usersById) {
        var user = usersById.get(request.getUserId());
        if (user == null) {
            return null;
        }
        var proposer = request.getRequestedBy() == null ? null : usersById.get(request.getRequestedBy());
        return new RoomJoinRequestDtos.JoinRequestDto(
                user.id(),
                user.username(),
                user.displayName(),
                roomMapper.buildUserAvatar(user),
                user.isActive(),
                request.getRequestedBy(),
                proposer == null ? null : proposer.displayName(),
                request.getRequestedAt());
    }

    private void publishResolved(String roomId, String userId, JoinRequestOutcome outcome) {
        publish(roomId, RealtimeEvents.joinRequestResolved(roomId, userId, outcome.wireValue()));
    }

    private void publish(String roomId, Map<String, Object> payload) {
        outboxService.saveEvent(ChannelNames.room(roomId), payload);
    }

    private static ApiException alreadyHandled() {
        return ApiException.conflict(ALREADY_HANDLED, "Yêu cầu này đã được xử lý");
    }
}
