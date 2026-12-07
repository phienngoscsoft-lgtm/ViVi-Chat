package com.example.chat.chat.room;

import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.room.joinrequest.JoinRequestOutcome;
import com.example.chat.chat.room.joinrequest.RoomJoinRequestRepository;
import com.example.chat.common.UlidCreator;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.common.realtime.RealtimeEvents;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;

/**
 * Đường DUY NHẤT đưa người vào một nhóm đang tồn tại.
 *
 * <p>Feature 037 có hai lối vào nhóm: thêm thẳng ({@link RoomMembershipService})
 * và duyệt yêu cầu tham gia ({@code RoomJoinRequestService}). Người được duyệt
 * phải được đối xử y hệt người được thêm thẳng (FR-012): xuất hiện trong danh
 * sách hội thoại, nhận push, cả nhóm thấy tin hệ thống. Gom về một chỗ để hai
 * lối không lệch nhau ở lần sửa đầu tiên (research.md QĐ-6).
 *
 * <p>Người gọi chịu trách nhiệm kiểm quyền, sĩ số và tính hợp lệ của danh sách
 * — lớp này chỉ thực thi việc đã được quyết.
 */
@Component
public class RoomMemberAdmission {

    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final MessageRepository messageRepo;
    private final MessageService messageService;
    private final OutboxService outboxService;
    private final RoomDtoMapper roomMapper;
    private final RoomBlockedUserRepository blockedUserRepo;
    private final RoomJoinRequestRepository joinRequestRepo;
    private final RoomAutoNameService autoNameService;

    public RoomMemberAdmission(ConversationMemberRepository memberRepo,
                               UserRepository userRepo,
                               MessageRepository messageRepo,
                               MessageService messageService,
                               OutboxService outboxService,
                               RoomDtoMapper roomMapper,
                               RoomBlockedUserRepository blockedUserRepo,
                               RoomJoinRequestRepository joinRequestRepo,
                               RoomAutoNameService autoNameService) {
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.messageRepo = messageRepo;
        this.messageService = messageService;
        this.outboxService = outboxService;
        this.roomMapper = roomMapper;
        this.blockedUserRepo = blockedUserRepo;
        this.joinRequestRepo = joinRequestRepo;
        this.autoNameService = autoNameService;
    }

    /**
     * Đưa {@code users} vào nhóm với vai trò thành viên thường, thời điểm tham gia
     * là lúc gọi (FR-021 — mốc lịch sử của 029 tính từ đây).
     *
     * @param actorId    người thực hiện — đứng tên tin hệ thống
     * @param systemText nội dung tin hệ thống, dùng tham chiếu {@code <@userId>}
     *                   để tên luôn là tên hiện tại (xem {@code MentionUtils})
     */
    @Transactional
    public List<RoomDtos.RoomMemberDto> admit(String roomId, String actorId,
                                             List<User> users, String systemText) {
        var now = Instant.now();
        var admitted = saveMembers(roomId, users, now);
        publishSystemMessage(roomId, actorId, systemText, now);
        announceJoined(roomId, users, now);
        clearPendingRequests(roomId, users);
        autoNameService.refreshAfterMembershipChange(roomId);
        return admitted;
    }

    private List<RoomDtos.RoomMemberDto> saveMembers(String roomId, List<User> users, Instant now) {
        var admitted = new ArrayList<RoomDtos.RoomMemberDto>();
        for (var user : users) {
            // Được đưa vào nhóm là được tha — giữ hành vi "thêm lại là bỏ chặn".
            blockedUserRepo.deleteByIdConversationIdAndIdUserId(roomId, user.id());
            memberRepo.save(new ConversationMemberEntity(
                    roomId, user.id(), ConversationMemberEntity.ROLE_MEMBER, now));
            admitted.add(new RoomDtos.RoomMemberDto(
                    user.id(), user.username(), user.displayName(),
                    roomMapper.buildUserAvatar(user),
                    ConversationMemberEntity.ROLE_MEMBER, now,
                    null, null, user.isActive()));
        }
        return admitted;
    }

    /**
     * Tin sự kiện hệ thống — hai lý do persist thay vì chỉ bắn event:
     * (1) FE render pill xám giữa khung chat báo biến cố thêm thành viên.
     * (2) Nhóm luôn có tin mới → người vừa vào chỉ cần refetch danh sách là thấy
     *     ngay, không phụ thuộc event ephemeral kênh system.
     */
    private void publishSystemMessage(String roomId, String actorId, String text, Instant now) {
        var actor = userRepo.findById(actorId).orElseThrow();
        var systemMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(), roomId, actorId, null,
                MessageContentType.SYSTEM, text, now);
        messageRepo.jdbcSave(systemMsg);

        var payload = messageService.buildPayload(
                        systemMsg, actorId, roomId, List.of(), null, false)
                .withSenderName(actor.displayName());
        outboxService.saveEvent(ChannelNames.room(roomId), payload);
    }

    /**
     * - {@code chat:room:{id}}: {@code room.member_added} (invalidate memberCount /
     *   danh sách thành viên ở mọi máy đang mở nhóm).
     * - {@code system:<userId>}: {@code room.joined} để người mới refetch và nhận
     *   push "bạn được thêm vào nhóm" ({@link RoomJoinedPushHandler}).
     */
    private void announceJoined(String roomId, List<User> users, Instant now) {
        var roomChannel = ChannelNames.room(roomId);
        for (var user : users) {
            outboxService.saveEvent(roomChannel, Map.of(
                    "type", "room.member_added",
                    "roomId", roomId,
                    "userId", user.id(),
                    "role", ConversationMemberEntity.ROLE_MEMBER,
                    "at", now.toEpochMilli()));
            outboxService.saveEvent("system:" + user.id(), Map.of(
                    "type", "room.joined",
                    "roomId", roomId,
                    "at", now.toEpochMilli()));
        }
    }

    /**
     * Người đã vào nhóm thì không còn gì để duyệt. Chỉ báo {@code resolved} cho
     * hàng xoá được: đường duyệt đã tự xoá yêu cầu trước khi gọi vào đây nên sẽ
     * không bị báo đôi.
     */
    private void clearPendingRequests(String roomId, List<User> users) {
        for (var user : users) {
            if (joinRequestRepo.deleteOne(roomId, user.id()) > 0) {
                outboxService.saveEvent(ChannelNames.room(roomId),
                        RealtimeEvents.joinRequestResolved(
                                roomId, user.id(), JoinRequestOutcome.APPROVED.wireValue()));
            }
        }
    }
}
