package com.example.chat.chat.room.settings;

import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.common.UlidCreator;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.common.realtime.RealtimeEvents;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Feature 029 — Đọc và ghi cấu hình nhóm.
 *
 * <p>Đọc mở cho mọi thành viên (FR-005) vì giao diện của họ phụ thuộc vào cấu
 * hình; ghi chỉ quản trị viên (FR-006). Mỗi lần ghi kéo theo ba việc: cập nhật
 * hàng, đẩy sự kiện realtime mang toàn bộ cấu hình mới (FR-022), và — riêng hai
 * cờ nặng nhất — một tin hệ thống trong hàng tin (FR-024a).
 */
@Service
public class RoomSettingsService {

    private final RoomSettingsRepository repository;
    private final RoomSettingsReader reader;
    private final RoomAccessGuard accessGuard;
    private final OutboxService outboxService;
    private final MessageRepository messageRepo;
    private final MessageService messageService;

    public RoomSettingsService(RoomSettingsRepository repository,
                               RoomSettingsReader reader,
                               RoomAccessGuard accessGuard,
                               OutboxService outboxService,
                               MessageRepository messageRepo,
                               MessageService messageService) {
        this.repository = repository;
        this.reader = reader;
        this.accessGuard = accessGuard;
        this.outboxService = outboxService;
        this.messageRepo = messageRepo;
        this.messageService = messageService;
    }

    /** FR-005 — mọi thành viên đọc được cấu hình của nhóm mình. */
    public RoomSettingsDtos.RoomSettingsDto get(String callerId, String roomId) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyMembership(callerId, roomId);
        return RoomSettingsDtos.RoomSettingsDto.from(reader.read(roomId));
    }

    /** FR-006 — chỉ trưởng/phó nhóm ghi được; ghi trọn bộ các cờ. */
    @Transactional
    public RoomSettingsDtos.RoomSettingsDto update(String callerId, String roomId,
                                                   RoomSettingsDtos.RoomSettingsDto req) {
        accessGuard.loadActiveRoom(roomId);
        accessGuard.verifyAdmin(callerId, roomId);

        var settings = repository.findById(roomId).orElseGet(() -> new RoomSettingsEntity(roomId));
        var systemMessages = describeHeavyChanges(settings, req);

        applyTo(settings, req, callerId);
        repository.save(settings);

        outboxService.saveEvent(ChannelNames.room(roomId),
                RealtimeEvents.roomSettingsUpdated(roomId, asMap(settings)));
        for (var text : systemMessages) {
            publishSystemMessage(roomId, callerId, text);
        }

        return RoomSettingsDtos.RoomSettingsDto.from(settings);
    }

    /**
     * Chèn hàng mặc định cho nhóm vừa tạo. Idempotent: gọi lại trên nhóm đã có
     * hàng không ghi đè giá trị quản trị viên đã đặt.
     */
    @Transactional
    public void createDefaultsIfAbsent(String roomId) {
        if (!repository.existsById(roomId)) {
            repository.save(new RoomSettingsEntity(roomId));
        }
    }

    private void applyTo(RoomSettingsEntity settings, RoomSettingsDtos.RoomSettingsDto req,
                         String callerId) {
        settings.setAllowMemberEditProfile(req.allowMemberEditProfile());
        settings.setAllowMemberPin(req.allowMemberPin());
        settings.setAllowMemberCreateNote(req.allowMemberCreateNote());
        settings.setAllowMemberCreatePoll(req.allowMemberCreatePoll());
        settings.setAllowMemberSendMessage(req.allowMemberSendMessage());
        settings.setHighlightAdminMessages(req.highlightAdminMessages());
        settings.setAllowNewMemberReadHistory(req.allowNewMemberReadHistory());
        // Feature 037 — vắng mặt là giữ nguyên, xem javadoc RoomSettingsDto.
        if (req.requireMemberApproval() != null) {
            settings.setRequireMemberApproval(req.requireMemberApproval());
        }
        settings.setUpdatedAt(Instant.now());
        settings.setUpdatedBy(callerId);
    }

    /**
     * FR-024a — Chỉ hai thay đổi nặng nhất mới để lại dấu vết trong hàng tin:
     * khoá/mở gửi tin, và bật/tắt đọc lịch sử. Năm cờ còn lại đổi lặng lẽ, nếu
     * không mỗi lần siết quyền sẽ rải năm tin hệ thống vào cuộc trò chuyện.
     *
     * <p>Gọi TRƯỚC khi ghi giá trị mới — cần giá trị cũ để biết cờ có thật sự đổi.
     */
    private List<String> describeHeavyChanges(RoomSettingsEntity current,
                                              RoomSettingsDtos.RoomSettingsDto next) {
        var texts = new ArrayList<String>();
        if (current.isAllowMemberSendMessage() != next.allowMemberSendMessage()) {
            texts.add(next.allowMemberSendMessage()
                    ? "Nhóm đã được mở, mọi thành viên gửi tin nhắn được"
                    : "Nhóm đã bị khoá, chỉ trưởng và phó nhóm gửi được tin nhắn");
        }
        if (current.isAllowNewMemberReadHistory() != next.allowNewMemberReadHistory()) {
            texts.add(next.allowNewMemberReadHistory()
                    ? "Thành viên mới đọc được tin nhắn gần nhất của nhóm"
                    : "Thành viên mới không đọc được tin nhắn trước lúc tham gia");
        }
        return texts;
    }

    /** Dùng đúng đường persist + publish mà tin "Nhóm đã được tạo" đang dùng. */
    private void publishSystemMessage(String roomId, String actorId, String text) {
        var message = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                roomId,
                actorId,
                null,
                MessageContentType.SYSTEM,
                text,
                Instant.now());
        messageRepo.jdbcSave(message);
        // senderName/avatar phải đi kèm: thông báo ngoài khung chat không tra được
        // danh sách thành viên nên thiếu tên là lộ userId thô.
        outboxService.saveEvent(ChannelNames.room(roomId),
                messageService.withSenderIdentity(
                        messageService.buildPayload(message, actorId, roomId, List.of(), null, false),
                        actorId));
    }

    /** LinkedHashMap để thứ tự cờ trong payload ổn định, dễ đọc khi debug. */
    private Map<String, Boolean> asMap(RoomSettingsEntity s) {
        var map = new LinkedHashMap<String, Boolean>();
        map.put("allowMemberEditProfile", s.isAllowMemberEditProfile());
        map.put("allowMemberPin", s.isAllowMemberPin());
        map.put("allowMemberCreateNote", s.isAllowMemberCreateNote());
        map.put("allowMemberCreatePoll", s.isAllowMemberCreatePoll());
        map.put("allowMemberSendMessage", s.isAllowMemberSendMessage());
        map.put("highlightAdminMessages", s.isHighlightAdminMessages());
        map.put("allowNewMemberReadHistory", s.isAllowNewMemberReadHistory());
        map.put("requireMemberApproval", s.isRequireMemberApproval());
        return map;
    }
}
