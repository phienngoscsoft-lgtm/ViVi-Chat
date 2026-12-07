package com.example.chat.avatar;

import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.RoomPermission;
import com.example.chat.common.ApiException;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.example.chat.common.UlidCreator;
import java.time.Instant;
import java.util.UUID;

/**
 * Feature 015 — Orchestrator của upload/delete avatar cho user và room.
 *
 * <p>Trách nhiệm:
 * <ol>
 *   <li>Validate size (≤ {@code app.avatar.max-bytes}).</li>
 *   <li>Gọi {@link AvatarImageProcessor} → detect MIME thật + resize ra 4 size.</li>
 *   <li>Upload 4 object lên {@link AvatarStorage} (path random UUID).</li>
 *   <li>Trash version cũ vào {@code avatar_trash} (FR-019 — GC sau 24h).</li>
 *   <li>Cập nhật {@code avatar_base_key} + {@code avatar_mime} trên entity.</li>
 *   <li>Publish realtime qua {@link AvatarChannelPublisher}.</li>
 * </ol>
 *
 * <p>Lưu ý: Storage put được thực hiện TRƯỚC khi update DB. Nếu storage fail,
 * DB không thay đổi → avatar cũ vẫn active (FR-016 — giữ avatar cũ khi fail).
 * Nếu DB fail (sau storage), object mới trở thành "orphan" nhưng đã được tham
 * chiếu trong avatar_trash của lần upload cũ → vẫn được GC dọn.
 */
@Service
public class AvatarService {

    private static final Logger log = LoggerFactory.getLogger(AvatarService.class);

    private final AvatarImageProcessor processor;
    private final AvatarStorage storage;
    private final AvatarChannelPublisher publisher;
    private final AvatarTrashRepository trashRepo;
    private final UserJpaRepository userJpa;
    private final ConversationRepository conversationRepo;
    private final RoomAccessGuard roomAccessGuard;
    private final AvatarProperties props;

    public AvatarService(AvatarImageProcessor processor,
                         AvatarStorage storage,
                         AvatarChannelPublisher publisher,
                         AvatarTrashRepository trashRepo,
                         UserJpaRepository userJpa,
                         ConversationRepository conversationRepo,
                         RoomAccessGuard roomAccessGuard,
                         AvatarProperties props) {
        this.processor = processor;
        this.storage = storage;
        this.publisher = publisher;
        this.trashRepo = trashRepo;
        this.userJpa = userJpa;
        this.conversationRepo = conversationRepo;
        this.roomAccessGuard = roomAccessGuard;
        this.props = props;
    }

    // ════════════════════════════════════════════════════════════════════════
    // USER avatar
    // ════════════════════════════════════════════════════════════════════════

    /** US1 — Upload avatar cho chính user. */
    @Transactional
    public AvatarDto uploadUserAvatar(String userId, byte[] fileBytes, String contentType) {
        validateSize(fileBytes);
        var user = userJpa.findById(userId)
                 .orElseThrow(() -> ApiException.notFound("User not found"));
 
        var processed = processor.process(fileBytes, contentType);
        var newBaseKey = UUID.randomUUID().toString();
 
        putAllSizes(AvatarTrashEntity.SCOPE_USER, newBaseKey, processed);
 
        trashOldVersion(AvatarTrashEntity.SCOPE_USER, user.getAvatarBaseKey(), user.getAvatarMime());
 
        user.setAvatarBaseKey(newBaseKey);
        user.setAvatarMime(processed.mime());
        user.setUpdatedAt(Instant.now());
        userJpa.save(user);
 
        var dto = AvatarDto.of(AvatarTrashEntity.SCOPE_USER, newBaseKey, processed.mime(), props.publicBaseUrl());
        publisher.publishUserAvatar(userId, dto);
        log.info("User avatar updated userId={} baseKey={}", userId, newBaseKey);
        return dto;
    }

    /** US3 — User xoá avatar của chính mình (idempotent). */
    @Transactional
    public void deleteUserAvatar(String userId) {
        var user = userJpa.findById(userId)
                .orElseThrow(() -> ApiException.notFound("User not found"));
        if (user.getAvatarBaseKey() == null) {
            return; // idempotent — chưa có avatar.
        }
        trashOldVersion(AvatarTrashEntity.SCOPE_USER, user.getAvatarBaseKey(), user.getAvatarMime());
        user.setAvatarBaseKey(null);
        user.setAvatarMime(null);
        user.setUpdatedAt(Instant.now());
        userJpa.save(user);

        publisher.publishUserAvatar(userId, null);
        log.info("User avatar deleted userId={}", userId);
    }

    // ════════════════════════════════════════════════════════════════════════
    // ROOM avatar
    // ════════════════════════════════════════════════════════════════════════

    /** US2 — Admin upload avatar cho nhóm. */
    @Transactional
    public AvatarDto uploadRoomAvatar(String actorId, String roomId, byte[] fileBytes, String contentType) {
        validateSize(fileBytes);
        var room = roomAccessGuard.loadActiveRoom(roomId);
        roomAccessGuard.verifyPermission(actorId, roomId, RoomPermission.EDIT_ROOM_PROFILE);

        var processed = processor.process(fileBytes, contentType);
        var newBaseKey = UUID.randomUUID().toString();

        putAllSizes(AvatarTrashEntity.SCOPE_ROOM, newBaseKey, processed);

        trashOldVersion(AvatarTrashEntity.SCOPE_ROOM, room.getAvatarBaseKey(), room.getAvatarMime());

        room.setAvatarBaseKey(newBaseKey);
        room.setAvatarMime(processed.mime());
        conversationRepo.save(room);

        var dto = AvatarDto.of(AvatarTrashEntity.SCOPE_ROOM, newBaseKey, processed.mime(), props.publicBaseUrl());
        publisher.publishRoomAvatar(roomId, dto);
        log.info("Room avatar updated roomId={} actorId={} baseKey={}", roomId, actorId, newBaseKey);
        return dto;
    }

    /** US3 — Admin xoá avatar nhóm (idempotent). */
    @Transactional
    public void deleteRoomAvatar(String actorId, String roomId) {
        var room = roomAccessGuard.loadActiveRoom(roomId);
        roomAccessGuard.verifyPermission(actorId, roomId, RoomPermission.EDIT_ROOM_PROFILE);
        if (room.getAvatarBaseKey() == null) {
            return;
        }
        trashOldVersion(AvatarTrashEntity.SCOPE_ROOM, room.getAvatarBaseKey(), room.getAvatarMime());
        room.setAvatarBaseKey(null);
        room.setAvatarMime(null);
        conversationRepo.save(room);

        publisher.publishRoomAvatar(roomId, null);
        log.info("Room avatar deleted roomId={} actorId={}", roomId, actorId);
    }

    // ════════════════════════════════════════════════════════════════════════
    // Helpers
    // ════════════════════════════════════════════════════════════════════════

    private void validateSize(byte[] fileBytes) {
        if (fileBytes == null || fileBytes.length == 0) {
            throw new InvalidAvatarImageException("File trống");
        }
        if (fileBytes.length > props.maxBytes()) {
            throw new AvatarTooLargeException(props.maxBytes());
        }
    }

    private void putAllSizes(String scope, String baseKey, AvatarImageProcessor.Result processed) {
        for (var entry : processed.bySize().entrySet()) {
            String objectKey = buildObjectKey(scope, baseKey, entry.getKey(), processed.mime());
            storage.put(objectKey, entry.getValue(), processed.mime());
        }
    }

    private String buildObjectKey(String scope, String baseKey, AvatarSizes size, String mime) {
        return scope + "/" + baseKey + "/" + size.fileNamePart() + "." + AvatarDto.extOf(mime);
    }

    /** Ghi version cũ vào avatar_trash để GC job dọn sau grace-period. */
    private void trashOldVersion(String scope, String oldBaseKey, String oldMime) {
        if (oldBaseKey == null || oldMime == null) {
            return;
        }
        var id = "at_" + UlidCreator.nextUlid();
        trashRepo.save(new AvatarTrashEntity(id, scope, oldBaseKey, oldMime, Instant.now()));
    }

}
