package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Chuyển quyền trưởng nhóm khỏi một người sắp không dùng app được nữa.
 *
 * <p>Trưởng nhóm là {@code conversations.created_by} — một người duy nhất, và là
 * người duy nhất giải tán nhóm, chuyển quyền trưởng nhóm hay tác động được lên
 * phó nhóm. Khoá tài khoản trưởng nhóm mà không làm gì thì nhóm đó kẹt vĩnh viễn:
 * phó nhóm không thay được, admin hệ thống cũng không (họ không phải thành viên).
 *
 * <p><b>Người kế nhiệm đến từ hai nguồn.</b> Ưu tiên người admin chỉ định trong
 * hộp thoại khoá — họ đang nhìn vào tình hình nhân sự thật, thứ mà không luật tự
 * động nào đoán được. Nhóm nào admin không chọn thì rơi về {@link #defaultSuccessorFor}:
 * phó nhóm vào sớm nhất, không có thì thành viên vào sớm nhất — cùng luật với lúc
 * phó nhóm cuối cùng rời nhóm ({@link RoomMembershipService#leaveRoom}).
 *
 * <p>Nhóm chỉ còn mỗi trưởng nhóm thì không có ai để chuyển — để nguyên, mở khoá
 * là dùng lại được.
 *
 * <p><b>Không đảo ngược được:</b> mở khoá tài khoản KHÔNG đòi lại quyền trưởng
 * nhóm, vì lúc đó nhóm đã có trưởng mới và giành lại sau lưng họ còn tệ hơn.
 * Trưởng nhóm cũ ở lại nhóm như một thành viên thường, không giữ quyền quản trị
 * nào — xem {@link #stripFormerOwnerPrivileges}. Màn quản trị nói rõ điều này
 * trước khi admin bấm khoá.
 */
@Component
public class RoomOwnershipReassigner {

    private static final Logger log = LoggerFactory.getLogger(RoomOwnershipReassigner.class);

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepository;
    private final OutboxService outboxService;

    public RoomOwnershipReassigner(ConversationRepository conversationRepo,
                                   ConversationMemberRepository memberRepo,
                                   UserRepository userRepository,
                                   OutboxService outboxService) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepository = userRepository;
        this.outboxService = outboxService;
    }

    /** Các nhóm mà người này đang làm trưởng — tập sẽ phải chuyển quyền khi khoá họ. */
    public List<ConversationEntity> roomsOwnedBy(String ownerId) {
        return conversationRepo.findActiveRoomsOwnedBy(ownerId);
    }

    /**
     * Ứng viên kế nhiệm của một nhóm, xếp theo đúng thứ tự mà luật tự động ưu tiên —
     * phần tử đầu chính là người sẽ được chọn nếu admin không chỉ định ai.
     *
     * <p>Dùng cho màn quản trị: admin cần thấy danh sách để chọn, và thấy gợi ý mặc
     * định là ai.
     */
    public List<ConversationMemberEntity> successorCandidates(String roomId, String leavingOwnerId) {
        var candidates = memberRepo.findByConversationId(roomId).stream()
                .filter(member -> !member.getUserId().equals(leavingOwnerId))
                .toList();
        return candidates.stream()
                .sorted(successionOrder(activeUserIdsAmong(candidates)))
                .toList();
    }

    private Set<String> activeUserIdsAmong(List<ConversationMemberEntity> members) {
        var ids = members.stream().map(ConversationMemberEntity::getUserId).toList();
        return userRepository.findAllById(ids).stream()
                .filter(User::isActive)
                .map(User::id)
                .collect(Collectors.toSet());
    }

    /**
     * @param chosenSuccessorByRoomId người admin chỉ định cho từng nhóm; nhóm vắng mặt
     *                                trong map thì dùng luật tự động
     * @return id các nhóm đã đổi trưởng — dùng cho log và cho test đọc kết quả
     */
    @Transactional
    public List<String> reassignRoomsOwnedBy(String leavingOwnerId,
                                             Map<String, String> chosenSuccessorByRoomId) {
        var choices = chosenSuccessorByRoomId == null ? Map.<String, String>of() : chosenSuccessorByRoomId;
        return roomsOwnedBy(leavingOwnerId).stream()
                .map(room -> reassign(room, leavingOwnerId, choices.get(room.getId())))
                .filter(Objects::nonNull)
                .toList();
    }

    /**
     * Kiểm tra trước khi khoá rằng mọi chỉ định đều dùng được, để thao tác khoá không
     * đi được nửa đường rồi hỏng.
     *
     * <p>Tài khoản đang bị khoá bị từ chối: trao nhóm cho họ thì nhóm kẹt y như
     * trước khi chuyển. Luật tự động thì vẫn chấp nhận họ ở bước cuối cùng — đó là
     * lựa chọn tốt nhất còn lại của một nhóm không còn ai hoạt động, khác hẳn với
     * việc admin chủ động gõ tên một người không mở được app.
     *
     * @throws ApiException 400 khi một chỉ định trỏ vào nhóm người này không làm trưởng,
     *                      vào người không phải thành viên nhóm đó, hoặc vào một tài
     *                      khoản đang bị khoá
     */
    public void validateSuccessorChoices(String leavingOwnerId,
                                         Map<String, String> chosenSuccessorByRoomId) {
        if (chosenSuccessorByRoomId == null || chosenSuccessorByRoomId.isEmpty()) return;

        var ownedRoomIds = roomsOwnedBy(leavingOwnerId).stream()
                .map(ConversationEntity::getId)
                .collect(Collectors.toSet());

        chosenSuccessorByRoomId.forEach((roomId, successorId) -> {
            if (!ownedRoomIds.contains(roomId)) {
                throw ApiException.badRequest("INVALID_SUCCESSOR_ROOM",
                        "Người này không phải trưởng nhóm của nhóm " + roomId);
            }
            if (successorId == null || successorId.equals(leavingOwnerId)) {
                throw ApiException.badRequest("INVALID_SUCCESSOR",
                        "Người kế nhiệm không hợp lệ cho nhóm " + roomId);
            }
            boolean isMember = memberRepo.existsById(
                    new ConversationMemberEntity.Key(roomId, successorId));
            if (!isMember) {
                throw ApiException.badRequest("INVALID_SUCCESSOR",
                        "Người được chọn không thuộc nhóm " + roomId);
            }
            boolean successorIsActive = userRepository.findById(successorId)
                    .filter(User::isActive)
                    .isPresent();
            if (!successorIsActive) {
                throw ApiException.badRequest("INVALID_SUCCESSOR",
                        "Người được chọn cho nhóm " + roomId + " đang bị khoá tài khoản");
            }
        });
    }

    /** @return id nhóm nếu đã chuyển được quyền, {@code null} nếu không có ai kế nhiệm */
    private String reassign(ConversationEntity room, String leavingOwnerId, String chosenSuccessorId) {
        var successor = chosenSuccessorId != null
                ? memberRepo.findById(new ConversationMemberEntity.Key(room.getId(), chosenSuccessorId)).orElse(null)
                : defaultSuccessorFor(room.getId(), leavingOwnerId);
        if (successor == null) {
            log.info("Nhóm roomId={} không còn ai ngoài trưởng nhóm bị khoá — giữ nguyên", room.getId());
            return null;
        }

        room.setOwnerId(successor.getUserId());
        conversationRepo.save(room);
        if (!successor.isAdmin()) {
            successor.setRole(ConversationMemberEntity.ROLE_ADMIN);
            memberRepo.save(successor);
        }
        stripFormerOwnerPrivileges(room.getId(), leavingOwnerId);

        outboxService.saveEvent(ChannelNames.room(room.getId()), Map.of(
                "type", "room.owner_transferred",
                "roomId", room.getId(),
                "oldOwnerId", leavingOwnerId,
                "newOwnerId", successor.getUserId(),
                "reason", "owner_deactivated",
                "at", Instant.now().toEpochMilli()));
        log.info("Nhóm roomId={} chuyển quyền trưởng nhóm {} → {} ({}) vì tài khoản bị khoá",
                room.getId(), leavingOwnerId, successor.getUserId(),
                chosenSuccessorId != null ? "admin chỉ định" : "luật tự động");
        return room.getId();
    }

    private ConversationMemberEntity defaultSuccessorFor(String roomId, String leavingOwnerId) {
        return successorCandidates(roomId, leavingOwnerId).stream().findFirst().orElse(null);
    }

    /**
     * Tài khoản còn hoạt động trước đã, rồi mới tới phó nhóm, rồi người vào sớm nhất.
     *
     * <p>Điều kiện đầu quan trọng nhất và dễ quên nhất: trao quyền trưởng nhóm cho một
     * tài khoản cũng đang bị khoá thì nhóm kẹt y như trước khi chuyển — đúng thứ mà cả
     * lớp này sinh ra để tránh. Người bị khoá vẫn nằm trong danh sách (nhóm có thể chỉ
     * còn toàn họ) nhưng luôn xếp sau cùng.
     *
     * <p>Tiêu chí cuối là {@code userId} — bắt buộc, không phải cho đẹp: mọi thành viên
     * được thêm trong cùng một transaction (điển hình là lúc tạo nhóm) mang đúng cùng
     * một {@code joined_at}, vì cột này để DB điền bằng {@code now()} mà {@code now()}
     * trong PostgreSQL là thời điểm bắt đầu transaction. Không có tiêu chí phá hoà,
     * "người vào sớm nhất" của một nhóm chưa từng thêm ai sau khi tạo sẽ là "người nào
     * đó" theo thứ tự trả về tuỳ ý của truy vấn.
     */
    private Comparator<ConversationMemberEntity> successionOrder(Set<String> activeUserIds) {
        return Comparator
                .comparing((ConversationMemberEntity member) ->
                        activeUserIds.contains(member.getUserId()), Comparator.reverseOrder())
                .thenComparing(ConversationMemberEntity::isAdmin, Comparator.reverseOrder())
                .thenComparing(ConversationMemberEntity::getJoinedAt)
                .thenComparing(ConversationMemberEntity::getUserId);
    }

    /**
     * Trưởng nhóm cũ ở lại nhóm nhưng mất sạch quyền quản trị.
     *
     * <p>KHÔNG hạ xuống phó nhóm như lúc họ tự chuyển quyền: tự bàn giao là hành
     * động tự nguyện của người vẫn đang làm việc, còn bị admin khoá là bị tước
     * quyền truy cập. Để lại quyền phó nhóm cho một tài khoản đã khoá vừa vô
     * nghĩa lúc này (họ không mở được app), vừa nguy hiểm về sau: mở khoá là
     * quyền quản trị tự sống lại mà không ai trao cho họ cả.
     *
     * <p>Tư cách thành viên thì giữ — khoá tài khoản không đụng vào dữ liệu hay
     * chỗ đứng của ai trong nhóm, và mở khoá xong họ vẫn đọc lại được lịch sử.
     */
    private void stripFormerOwnerPrivileges(String roomId, String userId) {
        memberRepo.findById(new ConversationMemberEntity.Key(roomId, userId))
                .filter(ConversationMemberEntity::isAdmin)
                .ifPresent(member -> {
                    member.setRole(ConversationMemberEntity.ROLE_MEMBER);
                    memberRepo.save(member);
                });
    }
}
