package com.example.chat.chat.appointment;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.time.ZoneOffset;
import java.time.ZonedDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import com.example.chat.common.UlidCreator;

@Component
public class AppointmentScheduler {

    private static final Logger log = LoggerFactory.getLogger(AppointmentScheduler.class);

    /** Tên hội thoại hiển thị khi không đặt tên nhóm — khớp fallback của {@code MessagePushHandler}. */
    private static final String FALLBACK_ROOM_NAME = "Nhóm chat";
    private static final String FALLBACK_PERSON_NAME = "Ai đó";
    /** Khớp {@code MyDocumentsIdentity.title} phía frontend — giữ tiếng Anh trên mọi giao diện. */
    private static final String SELF_CONTEXT_NAME = "My Documents";

    private final AppointmentRepository appointmentRepo;
    private final AppointmentAssigneeRepository assigneeRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final MessageRepository messageRepo;
    private final MessageService messageService;
    private final OutboxService outboxService;
    private final UserRepository userRepo;
    private final AvatarProperties avatarProperties;

    public AppointmentScheduler(AppointmentRepository appointmentRepo,
                                AppointmentAssigneeRepository assigneeRepo,
                                ConversationRepository conversationRepo,
                                ConversationMemberRepository memberRepo,
                                MessageRepository messageRepo,
                                MessageService messageService,
                                OutboxService outboxService,
                                UserRepository userRepo,
                                AvatarProperties avatarProperties) {
        this.appointmentRepo = appointmentRepo;
        this.assigneeRepo = assigneeRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.messageRepo = messageRepo;
        this.messageService = messageService;
        this.outboxService = outboxService;
        this.userRepo = userRepo;
        this.avatarProperties = avatarProperties;
    }

    @Scheduled(fixedDelay = 30000) // Chạy mỗi 30 giây
    @Transactional
    public void processDueAppointments() {
        Instant now = Instant.now();
        List<AppointmentEntity> dueApps = appointmentRepo.findByStatusAndAppointmentTimeLessThanEqual("active", now);

        if (dueApps.isEmpty()) {
            return;
        }

        log.info("Tìm thấy {} nhắc hẹn đến giờ kích hoạt", dueApps.size());

        for (AppointmentEntity app : dueApps) {
            try {
                triggerAppointment(app);
            } catch (Exception e) {
                log.error("Lỗi khi xử lý nhắc hẹn ID: " + app.getId(), e);
            }
        }
    }

    private void triggerAppointment(AppointmentEntity app) {
        ConversationEntity conversation = conversationRepo.findById(app.getConversationId()).orElse(null);
        if (conversation == null) {
            log.warn("Bỏ qua nhắc hẹn {} — hội thoại {} không còn tồn tại", app.getId(), app.getConversationId());
            advanceOrComplete(app);
            return;
        }

        List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
        List<String> recipientIds = resolveRecipients(app, members);

        // remindAll=true → hiển thị pill "⏰ Nhắc hẹn" công khai giữa khung chat cho
        // mọi thành viên (realtime). remindAll=false ("chỉ nhắc một số người") giữ
        // riêng tư: không tạo pill chung, chỉ đẩy push tới đúng các assignee.
        if (app.isRemindAll()) {
            publishReminderPill(app, conversation, members);
        }

        // Push cho đúng danh sách người nhận (gồm cả người tạo nếu họ thuộc danh sách).
        if (!recipientIds.isEmpty()) {
            publishReminderPush(app, conversation, members, recipientIds);
            publishReminderAlerts(app, conversation, members, recipientIds);
        }

        advanceOrComplete(app);
    }

    private List<String> resolveRecipients(AppointmentEntity app, List<ConversationMemberEntity> members) {
        if (app.isRemindAll()) {
            return members.stream().map(ConversationMemberEntity::getUserId).toList();
        }
        return assigneeRepo.findByAppointmentId(app.getId()).stream()
                .map(AppointmentAssigneeEntity::getUserId)
                .toList();
    }

    /** Tạo tin hệ thống + phát realtime để hiển thị pill nhắc hẹn trong hội thoại. */
    private void publishReminderPill(AppointmentEntity app, ConversationEntity conversation,
                                     List<ConversationMemberEntity> members) {
        MessageEntity systemMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                app.getConversationId(),
                app.getCreatorId(),
                null,
                MessageContentType.SYSTEM,
                "⏰ Nhắc hẹn: " + app.getTitle(),
                Instant.now()
        );
        messageRepo.jdbcSave(systemMsg);

        String channel = getChannelName(conversation, members);
        DmDtos.MessagePayload systemPayload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        systemMsg, app.getCreatorId(), getToField(conversation, members, app.getCreatorId()),
                        List.of(), null, false),
                app.getCreatorId());
        outboxService.saveEvent(channel, systemPayload);
        log.info("Đã phát pill nhắc hẹn {} vào kênh {}", app.getId(), channel);
    }

    /**
     * Đẩy 1 outbox event chuyên biệt để {@code OutboxService} gửi push cho từng
     * người nhận. Mỗi recipient mang sẵn chatId/isRoom để client điều hướng đúng
     * hội thoại khi chạm notification (DM: chatId là người còn lại; nhóm: roomId).
     * {@code contextName} là tên nhóm/người liên quan để {@link AppointmentReminderPushHandler}
     * ghép vào title push (vd "⏰ Nhắc hẹn · Team Backend"), {@code avatarUrl} (nếu có) để
     * thông báo hiện mặt hội thoại thay vì icon app.
     */
    private void publishReminderPush(AppointmentEntity app, ConversationEntity conversation,
                                     List<ConversationMemberEntity> members, List<String> recipientIds) {
        boolean isRoom = conversation.isRoom();

        List<Map<String, Object>> recipients = new ArrayList<>();
        for (String userId : recipientIds) {
            String chatId = isRoom ? conversation.getId() : otherMemberId(members, userId, conversation.getId());
            ReminderContext context = resolveContext(conversation, chatId);
            Map<String, Object> recipient = new HashMap<>();
            recipient.put("userId", userId);
            recipient.put("chatId", chatId);
            recipient.put("isRoom", String.valueOf(isRoom));
            recipient.put("contextName", context.name());
            putIfPresent(recipient, "avatarUrl", context.avatarUrl());
            recipients.add(recipient);
        }

        String channel = getChannelName(conversation, members);
        outboxService.saveEvent(channel, Map.of(
                "type", "appointment.reminder",
                "appointmentId", app.getId(),
                "title", app.getTitle(),
                "recipients", recipients));
        log.info("Đã lên lịch push nhắc hẹn {} cho {} người nhận", app.getId(), recipients.size());
    }

    /**
     * Báo động realtime tới kênh cá nhân {@code system:<userId>} của từng người nhận.
     *
     * <p>Push không thay được đường này: khi app đang mở, FCM foreground bị nuốt, còn
     * pill trong hội thoại thì im lặng với chính người tạo (client bỏ qua tin của mình)
     * và không tồn tại khi nhắc riêng ({@code remindAll=false}). Sự kiện riêng ở đây là
     * tín hiệu DUY NHẤT chắc chắn tới được mọi người nhận khi app đang chạy — client
     * dựng dải cảnh báo dính từ nó, không đi qua luật "đang xem thì thôi báo" của tin nhắn.
     */
    private void publishReminderAlerts(AppointmentEntity app, ConversationEntity conversation,
                                       List<ConversationMemberEntity> members, List<String> recipientIds) {
        boolean isRoom = conversation.isRoom();
        long remindAt = Instant.now().toEpochMilli();

        for (String userId : recipientIds) {
            String chatId = isRoom ? conversation.getId() : otherMemberId(members, userId, conversation.getId());
            ReminderContext context = resolveContext(conversation, chatId);
            Map<String, Object> alert = new HashMap<>();
            alert.put("type", "appointment.reminder");
            alert.put("appointmentId", app.getId());
            alert.put("title", app.getTitle());
            alert.put("chatId", chatId);
            alert.put("isRoom", isRoom);
            alert.put("contextName", context.name());
            alert.put("at", remindAt);
            putIfPresent(alert, "avatarUrl", context.avatarUrl());
            outboxService.saveEvent(ChannelNames.system(userId), alert);
        }
        log.info("Đã phát báo động nhắc hẹn {} tới {} kênh cá nhân", app.getId(), recipientIds.size());
    }

    /**
     * Hội thoại chứa nhắc hẹn, nhìn từ phía một người nhận: tên dùng cho title thông
     * báo và URL avatar 64px ({@code null} khi hội thoại chưa có avatar).
     */
    private record ReminderContext(String name, String avatarUrl) {}

    /**
     * Nhóm: tên + avatar nhóm (chung cho mọi người nhận). DM: tên + avatar người còn
     * lại (đã tính sẵn ở {@code chatId} — khác nhau tuỳ người nhận). Kho cá nhân: nhãn
     * cố định, không avatar.
     *
     * <p>Nhắc hẹn không có "người gửi" như tin nhắn nên thông báo mang mặt hội thoại,
     * khớp với title "⏰ Nhắc hẹn · &lt;tên hội thoại&gt;".
     */
    private ReminderContext resolveContext(ConversationEntity conversation, String chatId) {
        if (conversation.isRoom()) {
            return new ReminderContext(resolveRoomName(conversation), smallAvatarUrl(
                    AvatarTrashEntity.SCOPE_ROOM, conversation.getAvatarBaseKey(), conversation.getAvatarMime()));
        }
        if (conversation.isSelf()) {
            return new ReminderContext(SELF_CONTEXT_NAME, null);
        }
        return userRepo.findById(chatId)
                .map(person -> new ReminderContext(person.displayName(), smallAvatarUrl(
                        AvatarTrashEntity.SCOPE_USER, person.avatarBaseKey(), person.avatarMime())))
                .orElse(new ReminderContext(FALLBACK_PERSON_NAME, null));
    }

    private String resolveRoomName(ConversationEntity conversation) {
        String name = conversation.getName();
        return name != null && !name.isBlank() ? name : FALLBACK_ROOM_NAME;
    }

    private String smallAvatarUrl(String scope, String baseKey, String mime) {
        AvatarDto avatar = AvatarDto.ofNullable(scope, baseKey, mime, avatarProperties.publicBaseUrl());
        return avatar != null ? avatar.smallUrl() : null;
    }

    /** Payload đi qua outbox dạng JSON — bỏ hẳn field thay vì ghi null để client cũ không vấp. */
    private static void putIfPresent(Map<String, Object> target, String key, String value) {
        if (value != null) {
            target.put(key, value);
        }
    }

    /** Tính thời điểm lặp kế tiếp; nếu không lặp thì đánh dấu hoàn thành. */
    private void advanceOrComplete(AppointmentEntity app) {
        Instant nextTime = nextOccurrence(app.getRepeatType(), app.getAppointmentTime());
        if (nextTime != null) {
            app.setAppointmentTime(nextTime);
            app.setUpdatedAt(Instant.now());
            appointmentRepo.save(app);
            log.info("Đã lên lịch lặp lại tiếp theo cho nhắc hẹn ID: {}, thời gian mới: {}", app.getId(), nextTime);
        } else {
            app.setStatus("completed");
            app.setUpdatedAt(Instant.now());
            appointmentRepo.save(app);
            log.info("Đã hoàn thành lịch nhắc hẹn ID: {}", app.getId());
        }
    }

    private Instant nextOccurrence(String repeatType, Instant from) {
        return switch (repeatType == null ? "none" : repeatType.toLowerCase()) {
            case "daily" -> from.plus(1, ChronoUnit.DAYS);
            case "weekly" -> from.plus(7, ChronoUnit.DAYS);
            case "monthly" -> ZonedDateTime.ofInstant(from, ZoneOffset.UTC).plusMonths(1).toInstant();
            default -> null;
        };
    }

    /** userId của thành viên còn lại trong DM (≠ viewer); fallback về conversationId. */
    private String otherMemberId(List<ConversationMemberEntity> members, String viewerId, String conversationId) {
        return members.stream()
                .map(ConversationMemberEntity::getUserId)
                .filter(id -> !id.equals(viewerId))
                .findFirst()
                .orElse(conversationId);
    }

    private String getChannelName(ConversationEntity conversation, List<ConversationMemberEntity> members) {
        if (conversation.isRoom()) {
            return ChannelNames.room(conversation.getId());
        }
        if (conversation.isSelf()) {
            return ChannelNames.self(!members.isEmpty() ? members.get(0).getUserId() : conversation.getOwnerId());
        }
        if (members.size() < 2) return "chat:dm:" + conversation.getId();
        return ChannelNames.dm(members.get(0).getUserId(), members.get(1).getUserId());
    }

    private String getToField(ConversationEntity conversation, List<ConversationMemberEntity> members, String senderId) {
        if (conversation.isRoom()) {
            return conversation.getId();
        }
        if (conversation.isSelf()) {
            return senderId;
        }
        return otherMemberId(members, senderId, senderId);
    }
}
