package com.example.chat.chat.note;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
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
import com.example.chat.common.UlidCreator;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * Feature 027 — ghi chú của hội thoại (Bảng tin hội thoại).
 *
 * Ghi chú là thực thể riêng, không phải tin nhắn. Nhưng khi tạo thì backend sinh
 * thêm một tin {@code content_type='system'} để thành viên thấy ngay trong khung
 * chat — nếu không, ai không mở bảng tin sẽ không biết có ghi chú mới.
 *
 * Quyền: mọi thành viên tạo được · chỉ tác giả sửa · tác giả hoặc quản trị viên
 * nhóm xoá được (để dọn nội dung xấu của người đã rời nhóm).
 */
@Service
public class NoteService {

    /** Trần số ghi chú trả về cho bảng tin — bảng tin là nơi xem nhanh, không phải kho lưu trữ. */
    private static final int BOARD_NOTE_LIMIT = 50;

    /** Độ dài trích đoạn nội dung đưa vào tin hệ thống. */
    private static final int SYSTEM_PREVIEW_LENGTH = 60;

    private final NoteRepository noteRepo;
    private final ConversationRepository conversationRepo;
    private final ConversationMemberRepository memberRepo;
    private final UserRepository userRepo;
    private final MessageService messageService;
    private final MessageRepository messageRepo;
    private final OutboxService outboxService;
    private final DmProvisioningService dmProvisioning;
    private final RoomAccessGuard roomAccessGuard;
    private final RoomHistoryVisibility historyVisibility;
    private final AvatarProperties avatarProperties;

    public NoteService(NoteRepository noteRepo,
                       ConversationRepository conversationRepo,
                       ConversationMemberRepository memberRepo,
                       UserRepository userRepo,
                       MessageService messageService,
                       MessageRepository messageRepo,
                       OutboxService outboxService,
                       DmProvisioningService dmProvisioning,
                       RoomAccessGuard roomAccessGuard,
                       RoomHistoryVisibility historyVisibility,
                       AvatarProperties avatarProperties) {
        this.noteRepo = noteRepo;
        this.conversationRepo = conversationRepo;
        this.memberRepo = memberRepo;
        this.userRepo = userRepo;
        this.messageService = messageService;
        this.messageRepo = messageRepo;
        this.outboxService = outboxService;
        this.dmProvisioning = dmProvisioning;
        this.roomAccessGuard = roomAccessGuard;
        this.historyVisibility = historyVisibility;
        this.avatarProperties = avatarProperties;
    }

    @Transactional
    public NoteDtos.NoteView create(String creatorId, NoteDtos.CreateNoteRequest req) {
        ConversationEntity conversation = resolveConversation(creatorId, req.conversationId(), req.peerId());
        verifyMembership(creatorId, conversation.getId());
        roomAccessGuard.verifyPermission(creatorId, conversation.getId(), RoomPermission.CREATE_NOTE);

        Instant now = Instant.now();
        NoteEntity note = noteRepo.save(new NoteEntity(
                "note_" + UlidCreator.nextUlid(),
                conversation.getId(),
                creatorId,
                req.content().trim(),
                now,
                now,
                Boolean.TRUE.equals(req.pinned())));

        User creator = userRepo.findById(creatorId).orElseThrow();
        // `<@id>` thay vì tên đã ghép — tin hệ thống nằm lại trong lịch sử nên tên
        // phải được dịch lại theo hồ sơ hiện tại (xem MentionUtils).
        publishSystemNotice(conversation, creatorId,
                "%s đã tạo ghi chú: %s".formatted(
                        MentionUtils.reference(creatorId), preview(note.getContent())));
        publishNoteEvent(conversation, "note.created", note);

        return toView(note, creator);
    }

    @Transactional(readOnly = true)
    public List<NoteDtos.NoteView> listForBoard(String userId, String conversationId, String peerId) {
        var existing = findConversationForRead(userId, conversationId, peerId);
        if (existing.isEmpty()) {
            return List.of(); // hai người chưa từng nhắn nhau: chưa có bảng tin nào
        }
        ConversationEntity conversation = existing.get();
        verifyMembership(userId, conversation.getId());

        List<NoteEntity> notes = noteRepo.findByConversationIdOrderByPinnedDescCreatedAtDesc(
                conversation.getId(), Limit.of(BOARD_NOTE_LIMIT));

        // FR-020a — giới hạn lịch sử áp cho cả bảng tin, không chỉ hàng tin.
        Instant visibleFrom = historyVisibility.visibleFrom(userId, conversation);
        if (visibleFrom != null) {
            notes = notes.stream()
                    .filter(note -> note.getCreatedAt().isAfter(visibleFrom))
                    .toList();
        }

        // Nạp một lần cho toàn bộ tác giả — tránh N+1 khi bảng tin có nhiều ghi chú.
        Map<String, User> creatorsById = userRepo
                .findAllById(notes.stream().map(NoteEntity::getCreatorId).distinct().toList())
                .stream()
                .collect(java.util.stream.Collectors.toMap(User::id, user -> user));

        return notes.stream()
                .map(note -> toView(note, creatorsById.get(note.getCreatorId())))
                .toList();
    }

    /** Sửa nội dung — chỉ tác giả. Quản trị viên KHÔNG sửa được lời người khác. */
    @Transactional
    public NoteDtos.NoteView update(String userId, String noteId, String content) {
        NoteEntity note = requireNote(noteId);
        ConversationEntity conversation = requireConversation(note.getConversationId());
        verifyMembership(userId, conversation.getId());

        if (!userId.equals(note.getCreatorId())) {
            throw ApiException.forbidden("ACTION_FORBIDDEN", "Chỉ người tạo được sửa ghi chú này");
        }

        note.setContent(content.trim());
        note.setUpdatedAt(Instant.now());
        noteRepo.save(note);
        publishNoteEvent(conversation, "note.updated", note);

        return toView(note, userRepo.findById(note.getCreatorId()).orElse(null));
    }

    /**
     * Ghim / bỏ ghim ghi chú lên đầu bảng tin — tác giả hoặc quản trị viên nhóm.
     *
     * Ghim ở đây chỉ đổi thứ tự trong bảng tin, KHÔNG đụng tới ghim tin nhắn
     * (feature 025): ghi chú không phải tin nhắn nên không vào băng ghim đầu
     * khung chat và không tính vào trần số tin được ghim.
     */
    @Transactional
    public NoteDtos.NoteView setPinned(String userId, String noteId, boolean pinned) {
        NoteEntity note = requireNote(noteId);
        ConversationEntity conversation = requireConversation(note.getConversationId());
        verifyPinPermission(userId, note, conversation);

        if (note.isPinned() != pinned) {
            note.setPinned(pinned);
            noteRepo.save(note);
            publishNoteEvent(conversation, "note.updated", note);
        }
        return toView(note, userRepo.findById(note.getCreatorId()).orElse(null));
    }

    /** Xoá — tác giả hoặc quản trị viên nhóm. */
    @Transactional
    public void delete(String userId, String noteId) {
        NoteEntity note = requireNote(noteId);
        ConversationEntity conversation = requireConversation(note.getConversationId());
        verifyMembership(userId, conversation.getId());
        roomAccessGuard.verifyCreatorOrRoomAdmin(userId, note.getCreatorId(), conversation,
                "Chỉ người tạo ghi chú hoặc quản trị viên được phép xoá ghi chú này");

        noteRepo.delete(note);
        publishNoteEvent(conversation, "note.deleted", note);
    }

    /**
     * @param creator có thể null khi tài khoản tác giả đã bị xoá — khi đó hiển thị
     *                userId thay tên và không có avatar (client tự render chữ cái).
     */
    private NoteDtos.NoteView toView(NoteEntity note, User creator) {
        return new NoteDtos.NoteView(
                note.getId(),
                note.getConversationId(),
                note.getCreatorId(),
                creator == null ? note.getCreatorId() : creator.displayName(),
                creator == null ? null : AvatarDto.ofNullable(
                        AvatarTrashEntity.SCOPE_USER,
                        creator.avatarBaseKey(),
                        creator.avatarMime(),
                        avatarProperties.publicBaseUrl()),
                note.getContent(),
                note.getCreatedAt().toEpochMilli(),
                note.getUpdatedAt().toEpochMilli(),
                note.getUpdatedAt().isAfter(note.getCreatedAt()),
                note.isPinned());
    }

    private String preview(String content) {
        String oneLine = content.replaceAll("\\s+", " ").trim();
        return oneLine.length() <= SYSTEM_PREVIEW_LENGTH
                ? oneLine
                : oneLine.substring(0, SYSTEM_PREVIEW_LENGTH) + "…";
    }

    /**
     * Tin {@code content_type='system'} để ghi chú mới hiện trong khung chat.
     *
     * Dùng đúng cơ chế mà nhắc hẹn và sự kiện nhóm đang dùng — không tạo loại
     * tin mới, nên FE không phải sửa gì để render.
     */
    private void publishSystemNotice(ConversationEntity conversation, String actorId, String text) {
        MessageEntity systemMsg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                conversation.getId(),
                actorId,
                null,
                MessageContentType.SYSTEM,
                text,
                Instant.now());
        messageRepo.jdbcSave(systemMsg);

        DmDtos.MessagePayload payload = messageService.withSenderIdentity(
                messageService.buildPayload(
                        systemMsg, actorId, getToField(conversation, actorId), List.of(), null, false),
                actorId);
        outboxService.saveEvent(getChannelName(conversation), payload);
    }

    private void publishNoteEvent(ConversationEntity conversation, String type, NoteEntity note) {
        outboxService.saveEvent(getChannelName(conversation), Map.of(
                "type", type,
                "noteId", note.getId(),
                "conversationId", note.getConversationId(),
                "at", Instant.now().toEpochMilli()));
    }

    private NoteEntity requireNote(String noteId) {
        return noteRepo.findById(noteId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy ghi chú"));
    }

    private ConversationEntity requireConversation(String conversationId) {
        return conversationRepo.findById(conversationId)
                .orElseThrow(() -> ApiException.notFound("Conversation not found"));
    }

    /** Đường GHI: tạo ghi chú trong DM chưa có thì tạo luôn DM. */
    private ConversationEntity resolveConversation(String userId, String conversationId, String peerId) {
        if (conversationId != null && !conversationId.isBlank()) {
            return requireConversation(conversationId);
        }
        if (peerId != null && !peerId.isBlank()) {
            requireValidPeer(userId, peerId);
            return dmProvisioning.getOrCreate(userId, peerId);
        }
        throw ApiException.badRequest("INVALID_REQUEST", "Either conversationId or peerId must be provided");
    }

    /**
     * Đường ĐỌC không được tạo gì. Trước đây GET với {@code peerId} đi chung
     * {@link #resolveConversation}: chỉ mở bảng tin là sinh ra một hội thoại DM rỗng,
     * còn {@code peerId} không tồn tại thì vỡ khoá ngoại thành lỗi 500 (SEC-24).
     */
    private Optional<ConversationEntity> findConversationForRead(String userId, String conversationId,
                                                                  String peerId) {
        if (conversationId != null && !conversationId.isBlank()) {
            return Optional.of(requireConversation(conversationId));
        }
        if (peerId != null && !peerId.isBlank()) {
            return conversationRepo.findByDmKey(ChannelNames.dmKey(userId, peerId));
        }
        throw ApiException.badRequest("INVALID_REQUEST", "Either conversationId or peerId must be provided");
    }

    private void requireValidPeer(String userId, String peerId) {
        if (peerId.equals(userId)) {
            throw ApiException.badRequest("INVALID_PEER", "Không thể tạo ghi chú trong hội thoại với chính mình");
        }
        if (userRepo.findById(peerId).isEmpty()) {
            throw ApiException.notFound("Không tìm thấy người dùng");
        }
    }

    private void verifyMembership(String userId, String conversationId) {
        var key = new ConversationMemberEntity.Key(conversationId, userId);
        if (!memberRepo.existsById(key)) {
            throw ApiException.forbidden("NOT_A_MEMBER", "Bạn không phải thành viên của cuộc hội thoại này");
        }
    }

    /**
     * Feature 029 FR-010a — Trong NHÓM, ghim ghi chú là quyền theo cấu hình
     * ({@code allowMemberPin}) chứ không còn theo tác giả. Đây là ngoại lệ duy
     * nhất của nguyên tắc bảo toàn hành vi: trước đây chỉ tác giả hoặc quản trị
     * viên ghim được, nay mặc định mọi thành viên đều ghim được — cùng một luật
     * với ghim tin nhắn và ghim bình chọn.
     *
     * <p>DM giữ nguyên luật cũ: không có cấu hình nào để tra, nên chỉ tác giả.
     */
    private void verifyPinPermission(String userId, NoteEntity note, ConversationEntity conversation) {
        verifyMembership(userId, conversation.getId());
        if (conversation.isRoom()) {
            roomAccessGuard.verifyPermission(userId, conversation.getId(), RoomPermission.PIN_CONTENT);
            return;
        }
        roomAccessGuard.verifyCreatorOrRoomAdmin(userId, note.getCreatorId(), conversation,
                "Chỉ người tạo ghi chú hoặc quản trị viên được phép ghim ghi chú này");
    }

    private String getChannelName(ConversationEntity conversation) {
        if (conversation.isRoom()) {
            return ChannelNames.room(conversation.getId());
        }
        List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
        if (members.size() < 2) return "chat:dm:" + conversation.getId();
        return ChannelNames.dm(members.get(0).getUserId(), members.get(1).getUserId());
    }

    private String getToField(ConversationEntity conversation, String senderId) {
        if (conversation.isRoom()) {
            return conversation.getId();
        }
        List<ConversationMemberEntity> members = memberRepo.findByConversationId(conversation.getId());
        return members.stream()
                .map(ConversationMemberEntity::getUserId)
                .filter(id -> !id.equals(senderId))
                .findFirst()
                .orElse(senderId);
    }
}
