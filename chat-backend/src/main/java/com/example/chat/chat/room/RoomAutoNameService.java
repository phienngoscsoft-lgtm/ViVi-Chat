package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;

/**
 * Tên hiển thị của nhóm KHÔNG đặt tên — ghép từ tên vài thành viên đầu.
 *
 * <p>Tên ghép được lưu vào {@code conversations.name} như một bản sao và làm mới
 * mỗi khi dữ liệu nguồn đổi (thành viên đổi tên hiển thị, thêm/bớt thành viên),
 * thay vì ghép lại ở từng đường đọc. Đường đọc thì có bảy chỗ, trong đó vài chỗ
 * là SQL thuần ({@code ConversationSummaryRepository},
 * {@code MessageSearchRepository}) — ghép trong SQL vừa khó vừa dễ lệch nhau.
 *
 * <p>Chỉ nhóm có {@code name_is_auto = true} mới bị ghi đè. Người dùng đặt tên
 * tay một lần là cờ tắt vĩnh viễn.
 */
@Service
public class RoomAutoNameService {

    /** Số thành viên khác creator được ghép vào tên. */
    private static final int MAX_OTHER_MEMBERS_IN_NAME = 2;
    private static final int NAME_MAX_LENGTH = 100;

    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final OutboxService outboxService;

    public RoomAutoNameService(ConversationRepository conversationRepo,
                               ConversationMemberRepository memberRepo,
                               UserRepository userRepo,
                               OutboxService outboxService) {
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.outboxService = outboxService;
    }

    /**
     * Tên mặc định lúc tạo nhóm (FR-002): tên creator + tối đa 2 thành viên đầu.
     */
    public String generateForNewRoom(String creatorId, List<User> otherMembers) {
        var names = new ArrayList<String>();
        userRepo.findById(creatorId).ifPresent(creator -> names.add(creator.displayName()));
        for (int i = 0; i < Math.min(MAX_OTHER_MEMBERS_IN_NAME, otherMembers.size()); i++) {
            names.add(otherMembers.get(i).displayName());
        }
        return joinNames(names, otherMembers.size() > MAX_OTHER_MEMBERS_IN_NAME);
    }

    /**
     * Ghép lại tên của một nhóm từ danh sách thành viên hiện tại.
     *
     * @return tên mới nếu có thay đổi, {@code null} nếu nhóm đặt tên tay hoặc tên
     *         ghép ra vẫn y như cũ (không cần publish gì)
     */
    @Transactional
    public String recompute(ConversationEntity room) {
        if (!room.isNameIsAuto()) return null;

        String newName = buildFromCurrentMembers(room);
        if (newName.isEmpty() || newName.equals(room.getName())) return null;

        room.setName(newName);
        conversationRepo.save(room);
        return newName;
    }

    /** Như {@link #recompute(ConversationEntity)} nhưng nạp nhóm theo id. */
    @Transactional
    public String recompute(String roomId) {
        return conversationRepo.findById(roomId)
                .map(this::recompute)
                .orElse(null);
    }

    /**
     * Danh sách thành viên vừa đổi → ghép lại tên và báo {@code room.updated} lên
     * kênh nhóm nếu tên thật sự đổi. Nhóm đặt tên tay không bị đụng.
     *
     * <p>Gom về đây vì có hai nơi đổi danh sách thành viên: quản lý thành viên
     * (thêm/mời ra/rời/chặn) và duyệt yêu cầu tham gia (feature 037).
     */
    @Transactional
    public void refreshAfterMembershipChange(String roomId) {
        String newName = recompute(roomId);
        if (newName == null) return;
        outboxService.saveEvent(ChannelNames.room(roomId), Map.of(
                "type", "room.updated",
                "roomId", roomId,
                "name", newName,
                "at", Instant.now().toEpochMilli()));
    }

    /** Mọi nhóm tên tự sinh mà user này là thành viên — dùng khi user đổi tên. */
    public List<ConversationEntity> autoNamedRoomsOf(String userId) {
        return conversationRepo.findAutoNamedRoomsOfMember(userId);
    }

    /**
     * Creator đứng đầu (giữ đúng thứ tự lúc tạo nhóm), phần còn lại theo thời
     * điểm vào nhóm. Thành viên đã bị xoá khỏi hệ thống bị bỏ qua.
     */
    private String buildFromCurrentMembers(ConversationEntity room) {
        var members = memberRepo.findByConversationId(room.getId()).stream()
                .sorted(Comparator.comparing(ConversationMemberEntity::getJoinedAt))
                .map(ConversationMemberEntity::getUserId)
                .toList();

        var orderedIds = new ArrayList<String>();
        if (room.getOwnerId() != null && members.contains(room.getOwnerId())) {
            orderedIds.add(room.getOwnerId());
        }
        for (var memberId : members) {
            if (!orderedIds.contains(memberId)) orderedIds.add(memberId);
        }

        var names = new ArrayList<String>();
        for (var memberId : orderedIds) {
            if (names.size() > MAX_OTHER_MEMBERS_IN_NAME) break;
            userRepo.findById(memberId).ifPresent(user -> names.add(user.displayName()));
        }
        return joinNames(names, orderedIds.size() > names.size());
    }

    private String joinNames(List<String> names, boolean hasMore) {
        String joined = String.join(", ", names);
        if (hasMore) joined = joined + "…";
        return joined.length() > NAME_MAX_LENGTH
                ? joined.substring(0, NAME_MAX_LENGTH - 1) + "…"
                : joined;
    }
}
