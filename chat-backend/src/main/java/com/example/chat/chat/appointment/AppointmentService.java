package com.example.chat.chat.appointment;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MentionUtils;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.RoomPermission;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import com.example.chat.common.UlidCreator;

@Service
public class AppointmentService {

    private final AppointmentRepository appointmentRepo;
    private final AppointmentAssigneeRepository assigneeRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final MessageService messageService;
    private final MessageRepository messageRepo;
    private final OutboxService outboxService;
    private final DmProvisioningService dmProvisioning;
    private final RoomAccessGuard roomAccessGuard;
    private final RoomHistoryVisibility historyVisibility;

    public AppointmentService(AppointmentRepository appointmentRepo,
                              AppointmentAssigneeRepository assigneeRepo,
                              ConversationRepository conversationRepo,
                              ConversationMemberRepository memberRepo,
                              UserRepository userRepo,
                              MessageService messageService,
                              MessageRepository messageRepo,
                              OutboxService outboxService,
                              DmProvisioningService dmProvisioning,
                              RoomAccessGuard roomAccessGuard,
                              RoomHistoryVisibility historyVisibility) {
        this.appointmentRepo = appointmentRepo;
        this.assigneeRepo = assigneeRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.messageService = messageService;
        this.messageRepo = messageRepo;
        this.outboxService = outboxService;
        this.dmProvisioning = dmProvisioning;
        this.roomAccessGuard = roomAccessGuard;
        this.historyVisibility = historyVisibility;
    }

    @Transactional
    public Mono<DmDtos.MessagePayload> createAppointment(String creatorId, AppointmentDtos.CreateAppointmentRequest req) {
        ConversationEntity conversation;
        if (req.conversationId() != null && !req.conversationId().isBlank()) {
            conversation = conversationRepo.findById(req.conversationId())
                    .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        } else if (req.peerId() != null && !req.peerId().isBlank()) {
            conversation = dmProvisioning.getOrCreate(creatorId, req.peerId());
        } else {
            throw ApiException.badRequest("INVALID_REQUEST", "Either conversationId or peerId must be provided");
        }

        // Verify membership
        verifyMembership(creatorId, conversation.getId());
        // Feature 029 — nhắc hẹn dùng chung cờ với ghi chú (FR-011).
        roomAccessGuard.verifyPermission(creatorId, conversation.getId(), RoomPermission.CREATE_NOTE);

        // Validate time
        Instant appTime = Instant.ofEpochMilli(req.appointmentTime());
        if (appTime.isBefore(Instant.now())) {
            throw ApiException.badRequest("INVALID_APPOINTMENT_TIME", "Thời gian nhắc hẹn phải ở tương lai");
        }

        // Validate repeat type
        String repeatType = req.repeatType() != null ? req.repeatType().toLowerCase() : "none";
        if (!List.of("none", "daily", "weekly", "monthly").contains(repeatType)) {
            throw ApiException.badRequest("INVALID_REPEAT_TYPE", "Kiểu lặp lại không hợp lệ");
        }

        boolean remindAll = req.remindAll() != null ? req.remindAll() : true;
        List<String> assignees = req.assigneeIds() != null ? req.assigneeIds() : List.of();

        if (!remindAll) {
            if (assignees.isEmpty()) {
                throw ApiException.badRequest("INVALID_ASSIGNEES", "Phải chọn ít nhất 1 người nhận khi không nhắc nhở tất cả");
            }
            for (String assigneeId : assignees) {
                verifyMembership(assigneeId, conversation.getId());
            }
        }

        String appointmentId = "ap_" + UlidCreator.nextUlid();
        AppointmentEntity app = new AppointmentEntity(
                appointmentId,
                conversation.getId(),
                creatorId,
                req.title().trim(),
                appTime,
                repeatType,
                "active",
                remindAll,
                Instant.now(),
                Instant.now()
        );
        appointmentRepo.save(app);

        if (!remindAll) {
            for (String assigneeId : assignees) {
                assigneeRepo.save(new AppointmentAssigneeEntity(appointmentId, assigneeId));
            }
        }

        // Create message card in conversation
        DmDtos.SendMessageRequest sendReq = new DmDtos.SendMessageRequest(
                null,
                null,
                null,
                null,
                null,
                null,
                appointmentId,
                null,
                null,
                null,
                null
        );
        MessageService.Persisted persisted = messageService.persist(conversation.getId(), creatorId, sendReq);
        String channel = getChannelName(conversation);
        DmDtos.MessagePayload payload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        persisted.message(), creatorId, getToField(conversation, creatorId),
                        List.of(), persisted.parent(), false),
                creatorId);

        // RT-01 — Thẻ nhắc hẹn đi qua outbox (bắn sau AFTER_COMMIT, không "tin ma"
        // nếu transaction rollback). OutboxService bỏ qua push cho contentType
        // "appointment" nên giữ đúng hành vi cũ (tạo lịch không phát push).
        outboxService.saveEvent(channel, payload);
        return Mono.just(payload);
    }

    @Transactional
    public Mono<Void> updateAppointment(String userId, String id, AppointmentDtos.UpdateAppointmentRequest req) {
        AppointmentEntity app = appointmentRepo.findById(id)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy lịch nhắc hẹn"));

        if (!app.getStatus().equals("active")) {
            throw ApiException.badRequest("INVALID_APPOINTMENT_STATUS", "Chỉ có thể chỉnh sửa nhắc hẹn đang hoạt động");
        }

        ConversationEntity conversation = conversationRepo.findById(app.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));

        roomAccessGuard.verifyCreatorOrRoomAdmin(userId, app.getCreatorId(), conversation,
                "Chỉ người tạo lịch hoặc quản trị viên được phép thực hiện thao tác này");

        Instant appTime = Instant.ofEpochMilli(req.appointmentTime());
        if (appTime.isBefore(Instant.now())) {
            throw ApiException.badRequest("INVALID_APPOINTMENT_TIME", "Thời gian nhắc hẹn phải ở tương lai");
        }

        String repeatType = req.repeatType() != null ? req.repeatType().toLowerCase() : "none";
        if (!List.of("none", "daily", "weekly", "monthly").contains(repeatType)) {
            throw ApiException.badRequest("INVALID_REPEAT_TYPE", "Kiểu lặp lại không hợp lệ");
        }

        boolean remindAll = req.remindAll() != null ? req.remindAll() : true;
        List<String> assignees = req.assigneeIds() != null ? req.assigneeIds() : List.of();

        if (!remindAll) {
            if (assignees.isEmpty()) {
                throw ApiException.badRequest("INVALID_ASSIGNEES", "Phải chọn ít nhất 1 người nhận khi không nhắc nhở tất cả");
            }
            for (String assigneeId : assignees) {
                verifyMembership(assigneeId, conversation.getId());
            }
        }

        app.setTitle(req.title().trim());
        app.setAppointmentTime(appTime);
        app.setRepeatType(repeatType);
        app.setRemindAll(remindAll);
        app.setUpdatedAt(Instant.now());
        appointmentRepo.save(app);

        assigneeRepo.deleteByAppointmentId(id);
        if (!remindAll) {
            for (String assigneeId : assignees) {
                assigneeRepo.save(new AppointmentAssigneeEntity(id, assigneeId));
            }
        }

        userRepo.findById(userId).orElseThrow();
        // Tham chiếu `<@id>` để tên trong tin hệ thống đi theo hồ sơ hiện tại.
        String systemText = String.format("%s đã cập nhật nhắc hẹn: %s",
                MentionUtils.reference(userId), app.getTitle());

        // Create system notice
        MessageEntity systemMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                conversation.getId(),
                userId,
                null,
                MessageContentType.SYSTEM,
                systemText,
                Instant.now()
        );
        messageRepo.jdbcSave(systemMsg);

        String channel = getChannelName(conversation);
        DmDtos.MessagePayload systemPayload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        systemMsg, userId, getToField(conversation, userId), List.of(), null, false),
                userId);

        // RT-01 — System notice + appointment.updated đi qua outbox thay vì publish
        // reactive trong transaction. System message (contentType SYSTEM) không phát push.
        outboxService.saveEvent(channel, systemPayload);
        outboxService.saveEvent(channel, Map.of(
                "type", "appointment.updated",
                "appointmentId", id,
                "title", app.getTitle(),
                "appointmentTime", appTime.toEpochMilli(),
                "at", Instant.now().toEpochMilli()
        ));

        return Mono.empty();
    }

    @Transactional
    public Mono<Void> cancelAppointment(String userId, String id) {
        AppointmentEntity app = appointmentRepo.findById(id)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy lịch nhắc hẹn"));

        if (!app.getStatus().equals("active")) {
            throw ApiException.badRequest("INVALID_APPOINTMENT_STATUS", "Lịch nhắc hẹn đã hoàn thành hoặc đã huỷ");
        }

        ConversationEntity conversation = conversationRepo.findById(app.getConversationId())
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));

        roomAccessGuard.verifyCreatorOrRoomAdmin(userId, app.getCreatorId(), conversation,
                "Chỉ người tạo lịch hoặc quản trị viên được phép thực hiện thao tác này");

        app.setStatus("cancelled");
        app.setUpdatedAt(Instant.now());
        appointmentRepo.save(app);

        userRepo.findById(userId).orElseThrow();
        String systemText = String.format("%s đã huỷ nhắc hẹn: %s",
                MentionUtils.reference(userId), app.getTitle());

        // Create system notice
        MessageEntity systemMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                conversation.getId(),
                userId,
                null,
                MessageContentType.SYSTEM,
                systemText,
                Instant.now()
        );
        messageRepo.jdbcSave(systemMsg);

        String channel = getChannelName(conversation);
        DmDtos.MessagePayload systemPayload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        systemMsg, userId, getToField(conversation, userId), List.of(), null, false),
                userId);

        // RT-01 — System notice + appointment.cancelled đi qua outbox.
        outboxService.saveEvent(channel, systemPayload);
        outboxService.saveEvent(channel, Map.of(
                "type", "appointment.cancelled",
                "appointmentId", id,
                "at", Instant.now().toEpochMilli()
        ));

        return Mono.empty();
    }

    /**
     * Danh sách nhắc hẹn của 1 hội thoại (cho màn "Nhắc hẹn"). Resolve hội thoại
     * theo conversationId hoặc peerId; nếu là DM chưa từng tồn tại thì trả rỗng
     * (không tạo hội thoại mới chỉ để xem danh sách).
     */
    @Transactional(readOnly = true)
    public List<AppointmentDtos.AppointmentRef> listAppointments(String userId, String conversationId, String peerId) {
        ConversationEntity conversation;
        if (conversationId != null && !conversationId.isBlank()) {
            conversation = conversationRepo.findById(conversationId)
                    .orElseThrow(() -> ApiException.notFound("Conversation not found"));
        } else if (peerId != null && !peerId.isBlank()) {
            String dmKey = ChannelNames.dmKey(userId, peerId);
            var existing = conversationRepo.findByDmKey(dmKey);
            if (existing.isEmpty()) {
                return List.of();
            }
            conversation = existing.get();
        } else {
            throw ApiException.badRequest("INVALID_REQUEST", "Either conversationId or peerId must be provided");
        }

        verifyMembership(userId, conversation.getId());

        // FR-020a — nhắc hẹn tạo trước mốc tham gia cũng bị ẩn.
        Instant visibleFrom = historyVisibility.visibleFrom(userId, conversation);

        return appointmentRepo
                .findByConversationIdAndStatusNotOrderByAppointmentTimeAsc(conversation.getId(), "cancelled")
                .stream()
                .filter(app -> visibleFrom == null || app.getCreatedAt().isAfter(visibleFrom))
                .map(this::toRef)
                .toList();
    }

    private AppointmentDtos.AppointmentRef toRef(AppointmentEntity app) {
        List<String> assignees = app.isRemindAll() ? List.of()
                : assigneeRepo.findByAppointmentId(app.getId()).stream()
                        .map(AppointmentAssigneeEntity::getUserId)
                        .toList();
        return new AppointmentDtos.AppointmentRef(
                app.getId(),
                app.getConversationId(),
                app.getCreatorId(),
                app.getTitle(),
                app.getAppointmentTime().toEpochMilli(),
                app.getRepeatType(),
                app.getStatus(),
                app.isRemindAll(),
                assignees);
    }

    private void verifyMembership(String userId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không phải thành viên của cuộc hội thoại này");
        }
    }

    private String getChannelName(ConversationEntity conversation) {
        if (conversation.isRoom()) {
            return ChannelNames.room(conversation.getId());
        } else {
            // Find both members
            List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
            if (members.size() < 2) return "chat:dm:" + conversation.getId();
            return ChannelNames.dm(members.get(0).getUserId(), members.get(1).getUserId());
        }
    }

    private String getToField(ConversationEntity conversation, String senderId) {
        if (conversation.isRoom()) {
            return conversation.getId();
        } else {
            List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
            return members.stream()
                    .map(ConversationMemberEntity::getUserId)
                    .filter(id -> !id.equals(senderId))
                    .findFirst()
                    .orElse(senderId);
        }
    }
}
