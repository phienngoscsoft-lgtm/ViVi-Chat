package com.example.chat.chat.message;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.avatar.AvatarProperties;
import com.example.chat.avatar.AvatarTrashEntity;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.sticker.StickerDtos;
import com.example.chat.chat.sticker.StickerEntity;
import com.example.chat.chat.sticker.StickerService;
import com.example.chat.chat.reaction.ReactionDtos;
import com.example.chat.chat.appointment.AppointmentRepository;
import com.example.chat.chat.appointment.AppointmentAssigneeRepository;
import com.example.chat.chat.appointment.AppointmentAssigneeEntity;
import com.example.chat.chat.appointment.AppointmentDtos;
import com.example.chat.chat.attachment.AttachmentService;
import com.example.chat.chat.message.format.TextFormatDto;
import com.example.chat.chat.message.format.TextFormatSanitizer;
import com.example.chat.common.ApiException;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.example.chat.common.UlidCreator;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

/**
 * Feature 014 — Lõi gửi tin nhắn dùng chung cho DM và Room.
 *
 * <p>Trước feature 014, mọi logic (validate, idempotency, URL extract, reply ref,
 * persist) nằm trong {@code DmService.persistDmMessage}. Để Room reuse mà không
 * duplicate, tách thành service stateless: caller (DmService / RoomMessageController)
 * chịu trách nhiệm resolve conversation + verify membership + publish realtime; ở
 * đây chỉ làm phần persist + serialize.
 */
@Service
public class MessageService {

    private static final Logger log = LoggerFactory.getLogger(MessageService.class);
    private static final int REPLY_SNIPPET_MAX = 80;

    private final MessageRepository messageRepo;
    private final UserRepository userRepo;
    private final StickerService stickerService;
    private final AppointmentRepository appointmentRepo;
    private final AppointmentAssigneeRepository appointmentAssigneeRepo;
    private final AttachmentService attachmentService;
    private final AttachmentPayloadBuilder attachmentPayloadBuilder;
    private final com.example.chat.chat.poll.PollQueryService pollQueryService;
    private final MentionUtils mentionUtils;
    private final AvatarProperties avatarProperties;
    private final TextFormatSanitizer textFormatSanitizer;

    public MessageService(MessageRepository messageRepo,
                          UserRepository userRepo,
                          StickerService stickerService,
                          AppointmentRepository appointmentRepo,
                          AppointmentAssigneeRepository appointmentAssigneeRepo,
                          AttachmentService attachmentService,
                          AttachmentPayloadBuilder attachmentPayloadBuilder,
                          com.example.chat.chat.poll.PollQueryService pollQueryService,
                          MentionUtils mentionUtils,
                          AvatarProperties avatarProperties,
                          TextFormatSanitizer textFormatSanitizer) {
        this.messageRepo = messageRepo;
        this.userRepo = userRepo;
        this.stickerService = stickerService;
        this.appointmentRepo = appointmentRepo;
        this.appointmentAssigneeRepo = appointmentAssigneeRepo;
        this.attachmentService = attachmentService;
        this.attachmentPayloadBuilder = attachmentPayloadBuilder;
        this.pollQueryService = pollQueryService;
        this.mentionUtils = mentionUtils;
        this.avatarProperties = avatarProperties;
        this.textFormatSanitizer = textFormatSanitizer;
    }

    /**
     * Gắn danh tính người gửi (tên hiển thị + avatar) vào payload realtime.
     *
     * <p>Bắt buộc cho MỌI payload phát ra kênh chat: ngoài khung chat (thông báo
     * hệ thống, banner in-app, dòng xem trước) client không có danh sách thành
     * viên trong tay, nên thiếu {@code senderName} là nó lùi về userId thô và
     * người dùng thấy "u_01K…: …" thay vì tên.
     *
     * <p>Tra user một lượt nên KHÔNG gộp vào {@link #buildPayload} — chỗ đó còn
     * dựng cả trang lịch sử, gộp vào là thành một truy vấn mỗi tin.
     *
     * <p>Không tìm thấy user (đã bị xoá) → trả nguyên payload, client tự lo
     * fallback.
     */
    public DmDtos.MessagePayload withSenderIdentity(DmDtos.MessagePayload payload, String senderId) {
        return userRepo.findById(senderId)
                .map(sender -> payload
                        .withSenderName(sender.displayName())
                        .withSenderAvatar(AvatarDto.ofNullable(
                                AvatarTrashEntity.SCOPE_USER,
                                sender.avatarBaseKey(),
                                sender.avatarMime(),
                                avatarProperties.publicBaseUrl())))
                .orElse(payload);
    }

    /**
     * Kết quả persist — entity vừa lưu + parent (nếu là reply) để caller dùng
     * khi build payload (tránh re-query DB).
     *
     * <p>{@code replayed = true}: tin đã được lưu ở một lần gửi trước với cùng
     * clientMessageId. Caller PHẢI bỏ qua mọi side-effect (realtime, notify, push,
     * link preview…) — chúng đã chạy ở lần đầu, chạy lại là người nhận thấy trùng.
     */
    public record Persisted(MessageEntity message, MessageEntity parent, boolean replayed) {}

    /**
     * Persist tin nhắn vào conversation chỉ định. Validate exclusive fields,
     * idempotency theo clientMessageId, URL extract, reply ref snapshot.
     *
     * <p>Caller MUST đã verify caller có quyền gửi vào conversationId.
     */
    @Transactional
    public Persisted persist(String conversationId, String senderId,
                             DmDtos.SendMessageRequest req) {
        // Idempotency theo clientMessageId — retry mạng không tạo duplicate. Khoá
        // trước khi tìm để hai lần gửi đồng thời cùng mã không cùng lọt qua bước tìm.
        if (req.clientMessageId() != null && !req.clientMessageId().isBlank()) {
            messageRepo.lockClientMessageId(senderId, req.clientMessageId());
            var existing = messageRepo.jdbcFindBySenderIdAndClientMessageId(
                    senderId, req.clientMessageId());
            if (existing.isPresent()) {
                MessageEntity m = existing.get();
                log.debug("Replay clientMessageId senderId={} messageId={}", senderId, m.getId());
                return new Persisted(m, loadParent(m), true);
            }
        }

        // Validate: chính xác 1 nhóm nội dung, riêng attachment được kèm text
        // làm CAPTION (ảnh/tệp có lời nhắn, giống Zalo).
        boolean hasText = req.text() != null && !req.text().isBlank();
        boolean hasAttachment = req.attachment() != null
                && req.attachment().attachmentId() != null
                && !req.attachment().attachmentId().isBlank();
        boolean hasSticker = req.stickerId() != null && !req.stickerId().isBlank();
        boolean hasContact = req.contact() != null
                && req.contact().userId() != null && !req.contact().userId().isBlank();
        boolean hasAppointment = req.appointmentId() != null && !req.appointmentId().isBlank();
        boolean hasLocation = req.location() != null
                && req.location().latitude() != null && req.location().longitude() != null;
        boolean hasPoll = req.pollId() != null && !req.pollId().isBlank();
        int nonTextGroups = (hasAttachment ? 1 : 0)
                + (hasSticker ? 1 : 0) + (hasContact ? 1 : 0) + (hasAppointment ? 1 : 0)
                + (hasLocation ? 1 : 0) + (hasPoll ? 1 : 0);
        if (nonTextGroups == 0 && !hasText) {
            throw ApiException.badRequest("EMPTY_MESSAGE",
                    "Tin nhắn phải có text, attachment, sticker, contact, appointment, location hoặc poll");
        }
        if (nonTextGroups > 1) {
            throw ApiException.badRequest("CONFLICTING_FIELDS",
                    "Chỉ được gửi 1 trong: attachment, sticker, contact, appointment, location, poll");
        }
        // Text chỉ được đi kèm attachment. Sticker/danh thiếp/nhắc hẹn/vị trí/
        // bình chọn là thẻ tự đủ nghĩa — kèm text sẽ không có chỗ hiển thị.
        if (hasText && nonTextGroups == 1 && !hasAttachment) {
            throw ApiException.badRequest("CONFLICTING_FIELDS",
                    "Chỉ attachment mới được kèm text (caption)");
        }

        // Feature 016 (FR-007/FR-008) — attach theo attachmentId: load row thuộc
        // uploader, kiểm chứng nội dung thật (nếu upload qua presign) rồi chuyển
        // ATTACHED cùng transaction. Metadata lấy từ row đã kiểm chứng, KHÔNG
        // tin client khai.
        com.example.chat.chat.attachment.AttachmentEntity attachment = null;
        if (hasAttachment) {
            attachment = attachmentService.verifyAndAttach(
                    req.attachment().attachmentId(), senderId);
        }
        StickerEntity stickerEntity = null;
        if (hasSticker) {
            stickerEntity = stickerService.findStickerForSend(req.stickerId(), senderId);
        }
        // Danh thiếp chụp hồ sơ THẬT của người được giới thiệu từ DB. Trước đây tên,
        // username và avatarUrl lấy nguyên từ client: gửi được thẻ "Giám đốc X" mà
        // bấm vào lại nhắn cho kẻ gửi, và avatarUrl trỏ ra máy chủ ngoài thành pixel
        // theo dõi IP của mọi người xem tin (SEC-13).
        User contactUser = null;
        if (hasContact) {
            var contactUserId = req.contact().userId();
            contactUser = userRepo.findById(contactUserId)
                    .orElseThrow(() -> ApiException.badRequest("INVALID_CONTACT",
                            "User không tồn tại: " + contactUserId));
        }

        // contentType derive theo nhóm field non-null.
        String contentType;
        if (hasAttachment) {
            contentType = deriveContentType(attachment.getMime());
        } else if (hasSticker) {
            contentType = MessageContentType.STICKER;
        } else if (hasContact) {
            contentType = MessageContentType.CONTACT;
        } else if (hasAppointment) {
            contentType = MessageContentType.APPOINTMENT;
        } else if (hasLocation) {
            contentType = MessageContentType.LOCATION;
        } else if (hasPoll) {
            contentType = MessageContentType.POLL;
        } else {
            contentType = MessageContentType.TEXT;
        }

        var msg = new MessageEntity(
                "m_" + UlidCreator.nextUlid(),
                conversationId,
                senderId,
                req.clientMessageId(),
                contentType,
                req.text(),
                Instant.now());

        if (hasAttachment) {
            msg.setAttachmentId(attachment.getId());
            msg.setAttachmentObjectKey(attachment.getObjectKey());
            msg.setAttachmentMime(attachment.getMime());
            msg.setAttachmentSize(attachment.getSizeBytes());
            msg.setAttachmentName(attachment.getName());
            msg.setAttachmentWidth(attachment.getWidth());
            msg.setAttachmentHeight(attachment.getHeight());
            msg.setAttachmentDurationMs(attachment.getDurationMs());
        }
        if (hasSticker) {
            msg.setStickerId(stickerEntity.getId());
        }
        if (contactUser != null) {
            msg.setContactUserId(contactUser.id());
            msg.setContactUsername(contactUser.username());
            msg.setContactDisplayName(contactUser.displayName());
            msg.setContactAvatarUrl(contactAvatarUrlOf(contactUser));
        }
        if (hasAppointment) {
            msg.setAppointmentId(req.appointmentId());
        }
        if (hasLocation) {
            var loc = req.location();
            msg.setLocationLat(loc.latitude());
            msg.setLocationLng(loc.longitude());
            msg.setLocationLabel(loc.label());
            msg.setLocationAddress(loc.address());
        }
        if (hasPoll) {
            msg.setPollId(req.pollId());
        }

        // @mention — chỉ áp cho tin text. Lưu userId đã lọc (tồn tại thật, bỏ
        // trùng, bỏ chính người gửi), cắt tối đa MENTION_MAX. mentionsAll độc
        // lập (nhắc cả nhóm). Membership được lọc tự nhiên ở khâu push (chỉ
        // thành viên nhận tin), nên ở đây chỉ cần validate user tồn tại.
        if (hasText) {
            applyMentions(msg, senderId, req);
            // Feature 040 — định dạng chữ (kể cả chú thích tệp). Sai thì bỏ, chữ vẫn lưu.
            msg.setTextFormat(textFormatSanitizer.sanitize(req.format(), req.text()));
        }

        // URL extraction (feature 013).
        if (req.text() != null) {
            String url = UrlExtractor.firstUrlIn(req.text());
            if (url != null) {
                msg.setHasUrl(true);
                msg.setFirstUrl(url);
            }
        }

        // Reply ref (feature 003).
        MessageEntity parent = null;
        if (req.replyToMessageId() != null && !req.replyToMessageId().isBlank()) {
            // FOR SHARE: trích đoạn dưới đây là bản sao nội dung tin gốc. Thu hồi tin gốc
            // cùng lúc phải chờ tin trả lời này commit rồi mới dọn trích đoạn, nếu không
            // tin trả lời giữ nội dung đã thu hồi (rà soát DB 2026-09-26).
            parent = messageRepo.jdbcFindByIdForShare(req.replyToMessageId())
                    .orElseThrow(() -> ApiException.notFound("Reply target not found"));
            if (!parent.getConversationId().equals(conversationId)) {
                throw ApiException.notFound("Reply target not found");
            }
            if (parent.isRecalled()) {
                throw ApiException.conflict("REPLY_TO_RECALLED",
                        "Cannot reply to a recalled message");
            }
            // Tin gốc không có text (ảnh, file, sticker…) vẫn phải có mô tả, nếu
            // không panel trích dẫn của tin trả lời chỉ còn một khối trống.
            String rawSnippet = MessagePreviewText.of(
                    parent.getText(), parent.getContentType(), parent.getAttachmentName(),
                    parent.getTextFormat() != null);
            String snippet = MessageContentType.SYSTEM.equals(parent.getContentType())
                    ? mentionUtils.resolveReferences(rawSnippet)
                    : mentionUtils.resolveMentions(rawSnippet);
            if (snippet.length() > REPLY_SNIPPET_MAX) {
                snippet = snippet.substring(0, REPLY_SNIPPET_MAX);
            }
            String parentSenderName = userRepo.findById(parent.getSenderId())
                    .map(User::displayName)
                    .orElse(parent.getSenderId());
            msg.setReplyToMessageId(parent.getId());
            msg.setReplyToSnippet(snippet);
            msg.setReplyToSenderName(parentSenderName);
            // Tên là bản sao để đường đọc khỏi phải JOIN; id là khoá để cập nhật
            // lại bản sao đó khi người gửi tin gốc đổi tên hiển thị.
            msg.setReplyToSenderId(parent.getSenderId());
            msg.setReplyToIsRecalled(false);
        }

        var saved = messageRepo.jdbcSave(msg);
        return new Persisted(saved, parent, false);
    }

    /**
     * Build {@link DmDtos.MessagePayload} từ entity. Dùng cho cả DM và Room.
     *
     * @param to với DM = peerId của viewer; với Room = conversationId (roomId).
     */
    public DmDtos.MessagePayload buildPayload(
            MessageEntity m,
            String viewerId,
            String to,
            List<ReactionDtos.ReactionView> reactions,
            MessageEntity parent,
            boolean isBookmarked) {

        DisplayTexts displayTexts = displayTextsOf(m);
        DmDtos.ReplyToRef replyTo = null;
        if (m.getReplyToMessageId() != null && !m.getReplyToMessageId().isBlank()) {
            boolean parentRecalled = parent != null ? parent.isRecalled() : m.isReplyToIsRecalled();
            String snippet = parentRecalled ? null : m.getReplyToSnippet();
            replyTo = new DmDtos.ReplyToRef(
                    m.getReplyToMessageId(),
                    snippet,
                    m.getReplyToSenderName(),
                    parentRecalled);
        }

        List<ReactionDtos.ReactionView> safeReactions = m.isRecalled() ? List.of() : reactions;
        StickerDtos.StickerRef stickerRef = stickerService.refOrNullById(m.getStickerId());
        AppointmentDtos.AppointmentRef appointmentRef = getAppointmentRef(m.getAppointmentId());
        DmDtos.LocationRef locationRef = buildLocationRef(m);
        com.example.chat.chat.poll.PollDtos.PollRef pollRef =
                pollQueryService.buildRef(m.getPollId());
        // Bình chọn được chia sẻ sang hội thoại khác chỉ để XEM: giấu danh sách
        // người bình chọn (client suy "đã chọn"/"votedByMe" từ danh sách này,
        // nên thẻ chia sẻ luôn ở trạng thái chưa chọn — đúng ý đồ chỉ đọc).
        if (pollRef != null && m.isForwarded()) {
            pollRef = pollRef.withVotersHidden();
        }

        // Tin đã thu hồi không lộ ai được nhắc.
        List<String> mentionedIds = m.isRecalled() ? List.of()
                : (m.getMentionedUserIds() == null ? List.of() : m.getMentionedUserIds());
        boolean mentionsAll = !m.isRecalled() && m.isMentionsAll();

        return DmDtos.MessagePayload.of(
                m.getId(),
                m.getSenderId(),
                to,
                m.getContentType(),
                m.getText(),
                m.getCreatedAt().toEpochMilli(),
                m.getClientMessageId(),
                safeReactions,
                m.isRecalled(),
                m.isForwarded(),
                isBookmarked,
                replyTo,
                attachmentPayloadBuilder.refOf(m),
                stickerRef,
                buildContactRef(m),
                appointmentRef,
                locationRef,
                pollRef,
                DmDtos.linkPreviewRefOf(
                        m.getFirstUrl(), m.getLinkTitle(),
                        m.getLinkDescription(), m.getLinkImageUrl(),
                        m.getLinkSiteName()))
                .withText(displayTexts.chatBubble(), displayTexts.preview())
                .withMentions(mentionedIds, mentionsAll)
                .withCall(buildCallRef(m))
                .withFormat(TextFormatDto.from(m.getTextFormat()));
    }

    /**
     * Văn bản lưu người được nhắc dạng tham chiếu {@code <@userId>}, phải dịch
     * sang tên hiện tại ở đường đọc — nếu không, chuỗi thô lọt ra tận thông báo
     * đẩy và dòng xem trước trong danh sách hội thoại.
     *
     * <p>Dịch ở server chứ không ở client vì client chỉ tra được tên trong danh
     * sách thành viên HIỆN TẠI của nhóm: người đã rời nhóm sẽ mất tên, và mọi
     * nơi hiển thị text ngoài khung chat (thông báo, xem trước, tìm kiếm) đều
     * không có danh sách đó trong tay.
     *
     * <p>Tin hệ thống gọi tên người trong câu ("Alice đã thêm Dave") nên bỏ dấu
     * {@code @}; tin thường thì đó là một lượt nhắc nên giữ.
     *
     * <p>Văn bản không chứa tham chiếu nào — gồm mọi tin cũ — trả về nguyên văn.
     */
    private record DisplayTexts(String chatBubble, String preview) {}

    /**
     * Dựng cùng lúc hai bản văn bản để tin hệ thống chỉ phải dịch tham chiếu MỘT
     * lần — tính riêng lẻ thì mỗi tin hệ thống sinh hai lượt tra tên người dùng.
     *
     * <p>Tin thường giữ tham chiếu thô ở bản khung chat: khung chat có danh sách
     * thành viên (đã áp tên gợi nhớ người xem tự đặt) nên dịch ra được đúng cái
     * tên người đó muốn thấy. Tin hệ thống thì không — nó vẽ bằng một pill trơn
     * không biết gì về thành viên — nên dịch sẵn ở đây.
     */
    private DisplayTexts displayTextsOf(MessageEntity m) {
        if (m.isRecalled()) return new DisplayTexts(null, null);
        if (MessageContentType.SYSTEM.equals(m.getContentType())) {
            String resolved = mentionUtils.resolveReferences(m.getText());
            return new DisplayTexts(resolved, resolved);
        }
        return new DisplayTexts(m.getText(), mentionUtils.resolveMentions(m.getText()));
    }

    /** Feature 017 — dựng CallRef từ metadata snapshot (không JOIN bảng calls). */
    private static com.example.chat.chat.call.CallDtos.CallRef buildCallRef(MessageEntity m) {
        var meta = m.getMetadata();
        if (meta == null || meta.getCallId() == null) {
            return null;
        }
        return new com.example.chat.chat.call.CallDtos.CallRef(
                meta.getCallId(),
                meta.getCallMediaType(),
                meta.getCallOutcome(),
                meta.getCallDurationSeconds(),
                meta.getCallInitiatorId());
    }

    private static final int MENTION_MAX = 100;

    /** Lọc & lưu danh sách userId được nhắc + cờ nhắc cả nhóm vào metadata. */
    private void applyMentions(MessageEntity msg, String senderId,
                              DmDtos.SendMessageRequest req) {
        if (Boolean.TRUE.equals(req.mentionsAll())) {
            msg.setMentionsAll(true);
        }
        List<String> requested = req.mentionedUserIds();
        if (requested == null || requested.isEmpty()) {
            return;
        }
        List<String> distinct = requested.stream()
                .filter(id -> id != null && !id.isBlank() && !id.equals(senderId))
                .distinct()
                .limit(MENTION_MAX)
                .toList();
        if (distinct.isEmpty()) {
            return;
        }
        List<String> existingIds = userRepo.findAllById(distinct).stream()
                .map(User::id)
                .toList();
        if (!existingIds.isEmpty()) {
            msg.setMentionedUserIds(existingIds);
        }
    }

    private AppointmentDtos.AppointmentRef getAppointmentRef(String appointmentId) {
        if (appointmentId == null || appointmentId.isBlank()) return null;
        return appointmentRepo.findById(appointmentId).map(app -> {
            List<String> assignees = app.isRemindAll() ? List.of() :
                appointmentAssigneeRepo.findByAppointmentId(app.getId()).stream()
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
                assignees
            );
        }).orElse(null);
    }

    private MessageEntity loadParent(MessageEntity m) {
        if (m.getReplyToMessageId() == null || m.getReplyToMessageId().isBlank()) return null;
        return messageRepo.jdbcFindById(m.getReplyToMessageId()).orElse(null);
    }

    /** Feature 008/009 — derive contentType từ mime của attachment. */
    public static String deriveContentType(String mime) {
        if (mime == null) return MessageContentType.FILE;
        if (mime.startsWith("image/")) return MessageContentType.IMAGE;
        if (mime.startsWith("video/")) return MessageContentType.VIDEO;
        if (mime.startsWith("audio/")) return MessageContentType.AUDIO;
        return MessageContentType.FILE;
    }

    private static DmDtos.LocationRef buildLocationRef(MessageEntity m) {
        if (m.getLocationLat() == null || m.getLocationLng() == null) return null;
        return new DmDtos.LocationRef(
                m.getLocationLat(),
                m.getLocationLng(),
                m.getLocationLabel(),
                m.getLocationAddress());
    }

    /** Ảnh cỡ vừa của người được giới thiệu; null khi họ chưa đặt avatar (client vẽ chữ cái). */
    private String contactAvatarUrlOf(User user) {
        var avatar = AvatarDto.ofNullable(AvatarTrashEntity.SCOPE_USER,
                user.avatarBaseKey(), user.avatarMime(), avatarProperties.publicBaseUrl());
        return avatar == null ? null : avatar.mediumUrl();
    }

    private static DmDtos.ContactRef buildContactRef(MessageEntity m) {
        if (m.getContactUserId() == null) return null;
        return new DmDtos.ContactRef(
                m.getContactUserId(),
                m.getContactUsername(),
                m.getContactDisplayName(),
                m.getContactAvatarUrl());
    }
}
