package com.example.chat.chat.dm;

import com.example.chat.avatar.AvatarDto;
import com.example.chat.chat.linkpreview.LinkPreviewDtos;
import com.example.chat.chat.message.format.TextFormatDto;
import com.example.chat.chat.pin.PinDtos;
import com.example.chat.chat.reaction.ReactionDtos;
import com.example.chat.chat.sticker.StickerDtos;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.util.List;

public final class DmDtos {
    private DmDtos() {}

    /**
     * Request gửi 1 tin DM. Phải có chính xác 1 trong 4 (mutually exclusive):
     * - `text` không rỗng (tin text, contentType="text")
     * - `attachment` không null (tin image/video/file, contentType derive từ mime)
     * - `stickerId` không rỗng (tin sticker, contentType="sticker")
     * - `contact` không null (tin danh thiếp, contentType="contact")
     *
     * <p>≥2 nhóm cùng non-null → 400 {@code CONFLICTING_FIELDS}.
     * <p>Tất cả null → 400 {@code EMPTY_MESSAGE}.
     * <p>Validation cross-field thực hiện trong {@link DmService}.
     */
    public record SendMessageRequest(
            @Size(max = 4000, message = "Tin nhắn tối đa 4000 ký tự") String text,
            // Cột messages.client_message_id là varchar(64): dài hơn thì lỗi 500 ở DB.
            @Size(max = 64) String clientMessageId,
            @Size(max = 40) String replyToMessageId,
            // @Valid: không có nó thì các @Size bên trong record con không bao giờ
            // được kiểm — nhãn vị trí dài vài MB lọt vào metadata và phát cho cả nhóm (SEC-14).
            @Valid AttachmentSendRef attachment,
            @Size(max = 64) String stickerId,
            @Valid ContactRef contact,
            String appointmentId,
            @Valid LocationRef location,
            String pollId,
            // @mention (chỉ tin nhóm): userId người được nhắc + cờ nhắc cả nhóm.
            // Server validate & lọc; client không cần chính xác tuyệt đối.
            @Size(max = 100) List<@Size(max = 40) String> mentionedUserIds,
            Boolean mentionsAll,
            // Feature 040 — định dạng chữ (kể cả chú thích tệp). Sai thì bị bỏ
            // âm thầm ở TextFormatSanitizer; chỉ vượt trần mới 400.
            @Valid TextFormatDto format
    ) {
        /**
         * Tin do server tự dựng (nhắc hẹn, bình chọn…) hoặc test — không có định dạng.
         */
        public SendMessageRequest(String text, String clientMessageId, String replyToMessageId,
                                  AttachmentSendRef attachment, String stickerId, ContactRef contact,
                                  String appointmentId, LocationRef location, String pollId,
                                  List<String> mentionedUserIds, Boolean mentionsAll) {
            this(text, clientMessageId, replyToMessageId, attachment, stickerId, contact,
                    appointmentId, location, pollId, mentionedUserIds, mentionsAll, null);
        }
    }

    /**
     * Feature — Vị trí chia sẻ. Snapshot toạ độ + nhãn/địa chỉ tại send-time,
     * lưu vào messages.metadata (không live re-fetch). {@code label} là tên
     * ngắn ("Vị trí hiện tại" hoặc tên địa điểm); {@code address} là địa chỉ
     * đầy đủ (có thể null nếu reverse-geocode thất bại).
     */
    public record LocationRef(
            @NotNull Double latitude,
            @NotNull Double longitude,
            @Size(max = 200) String label,
            @Size(max = 500) String address
    ) {}

    /**
     * Feature 012 — Snapshot info user trong card danh thiếp. Lưu denormalized
     * vào messages.contact_* tại send-time; không live re-fetch khi serialize
     * (tránh privacy leak khi user đổi tên). Server chỉ validate `userId` tồn
     * tại; các field khác tin client snapshot.
     */
    public record ContactRef(
            @Size(max = 40) String userId,
            @Size(max = 120) String username,
            @Size(max = 255) String displayName,
            @Size(max = 500) String avatarUrl
    ) {}

    /**
     * Snapshot tin gốc đang được quote. `snippet`/`senderName` là snapshot tại
     * thời điểm gửi; `isRecalled` được server tính runtime bằng JOIN với
     * {@code messages.recalled_at} của tin gốc.
     */
    public record ReplyToRef(
            String messageId,
            String snippet,
            String senderName,
            boolean isRecalled
    ) {}

    /**
     * Feature 016 — Tham chiếu attachment trong request gửi tin nhắn. Client
     * chỉ gửi `attachmentId` nhận được từ `POST /api/attachments[/presign]`;
     * server tự load metadata đã kiểm chứng từ bảng attachments (không tin
     * metadata client khai).
     */
    public record AttachmentSendRef(@Size(max = 40) String attachmentId) {}

    /**
     * Payload attachment trong MỌI response chứa tin nhắn (feature 008; siết
     * bảo mật feature 016). `url` là presigned GET ngắn hạn — hết hạn tại
     * `urlExpiresAt` (epoch millis); client dùng `id` làm cache key và gọi
     * `GET /api/attachments/{id}/url` để lấy link mới.
     */
    public record AttachmentRef(
            String id,
            String url,
            Long urlExpiresAt,
            String mime,
            long size,
            String name,
            Integer width,
            Integer height,
            Long durationMs,
            // Feature 031 — Diện lưu trữ, CHỈ set cho tin trong kho cá nhân.
            // Hội thoại 1-1 và nhóm luôn null: hạn mức không áp cho chúng (FR-028).
            String storageClass,
            Long expiresAt
    ) {
        /** Bản copy mang nhãn diện lưu trữ của kho. */
        public AttachmentRef withStorage(String storageClass, Long expiresAt) {
            return new AttachmentRef(id, url, urlExpiresAt, mime, size, name,
                    width, height, durationMs, storageClass, expiresAt);
        }
    }

    /**
     * Payload tin nhắn DM dùng cho cả HTTP response và realtime event.
     * Field {@code type} = "message" để client phân biệt với reaction event
     * (cùng dùng channel `chat:dm:*`). Field {@code contentType} = "text" |
     * "image" | "video" | "file" | "sticker" để client switch widget render.
     */
    public record MessagePayload(
            String type,
            String contentType,
            String id,
            String from,
            String to,
            String text,
            long ts,
            String clientMessageId,
            List<ReactionDtos.ReactionView> reactions,
            boolean isRecalled,
            boolean isForwarded,
            boolean isBookmarked,
            ReplyToRef replyTo,
            AttachmentRef attachment,
            StickerDtos.StickerRef sticker,
            ContactRef contact,
            com.example.chat.chat.appointment.AppointmentDtos.AppointmentRef appointment,
            LocationRef location,
            com.example.chat.chat.poll.PollDtos.PollRef poll,
            // Feature 017 (call) — lịch sử cuộc gọi, chỉ set với contentType=call.
            com.example.chat.chat.call.CallDtos.CallRef call,
            // Feature 017 — Rich link preview. Null khi tin không có URL hoặc
            // fetcher chưa chạy/lỗi. Khi fetcher xong → publish event riêng
            // `message.link_preview.updated` để client áp dụng.
            LinkPreviewDtos.LinkPreviewRef linkPreview,
            // Tên hiển thị (global display name) của người gửi. Chỉ set cho tin
            // nhắn nhóm broadcast realtime, để client hiển thị preview
            // "<sender>: <text>" trong danh sách hội thoại ngay khi tin đến mà
            // không cần chờ load room members. Null với DM (client tự biết peer).
            String senderName,
            // Avatar người gửi, đi kèm vì cùng lý do với senderName: client phải
            // vẽ được thông báo hệ thống (avatar người gửi cụ thể — feature 032
            // FR-003) NGAY khi tin đến, không kịp chờ load room members. Chỉ set
            // cho tin nhắn nhóm broadcast realtime; null với DM (client đã có
            // avatar peer) và khi người gửi chưa đặt avatar.
            AvatarDto senderAvatar,
            // @mention — userId người được nhắc (bền khi đổi tên) + cờ nhắc cả
            // nhóm. Client dùng để quyết định "mình có bị nhắc không" thay cho
            // so khớp text. Rỗng/false với tin không có mention hoặc tin đã thu hồi.
            List<String> mentionedUserIds,
            boolean mentionsAll,
            // Feature 029 — vai trò HIỆN TẠI của người gửi trong nhóm ("admin" |
            // "member"). Null với DM và kho cá nhân. Server LUÔN trả trường này
            // bất kể cờ highlightAdminMessages: cờ đó chỉ quyết định client có vẽ
            // nhãn hay không (research.md QĐ-D). Lọc ở server sẽ buộc mọi client
            // nạp lại toàn bộ lịch sử mỗi lần gạt một cờ thuần hiển thị.
            String senderRole,
            // Bản văn bản đã dịch `<@userId>` thành "@Tên" bằng tên hiển thị toàn
            // cục. `text` cố tình giữ tham chiếu thô để client dịch theo BIỆT DANH
            // mà người xem tự đặt (danh sách thành viên server trả đã áp biệt
            // danh); nhưng dòng xem trước và thông báo không có danh sách đó
            // trong tay nên phải dùng bản dựng sẵn này.
            String previewText,
            // Feature 040 — định dạng chữ. Null khi tin không định dạng, đã thu
            // hồi, hoặc không có chữ. Có mặt (kể cả rỗng) → client KHÔNG áp luật
            // cặp dấu `*…*` cũ lên `text`. Client cũ bỏ qua trường này và vẫn đọc
            // đủ chữ, vì ký hiệu danh sách nằm sẵn trong `text`.
            TextFormatDto format
    ) {
        public static MessagePayload of(String id, String from, String to,
                                        String contentType, String text,
                                        long ts, String clientMessageId,
                                        List<ReactionDtos.ReactionView> reactions,
                                        boolean isRecalled, boolean isForwarded,
                                        boolean isBookmarked, ReplyToRef replyTo,
                                        AttachmentRef attachment,
                                        StickerDtos.StickerRef sticker,
                                        ContactRef contact,
                                        LinkPreviewDtos.LinkPreviewRef linkPreview) {
            String safeText = isRecalled ? null : text;
            AttachmentRef safeAttach = isRecalled ? null : attachment;
            StickerDtos.StickerRef safeSticker = isRecalled ? null : sticker;
            ContactRef safeContact = isRecalled ? null : contact;
            LinkPreviewDtos.LinkPreviewRef safePreview = isRecalled ? null : linkPreview;
            return new MessagePayload("message", contentType, id, from, to,
                    safeText, ts, clientMessageId,
                    reactions == null ? List.of() : reactions,
                    isRecalled, isForwarded, isBookmarked, replyTo,
                    safeAttach, safeSticker, safeContact, null, null, null, null, safePreview, null, null,
                    List.of(), false, null, safeText, null);
        }

        public static MessagePayload of(String id, String from, String to,
                                        String contentType, String text,
                                        long ts, String clientMessageId,
                                        List<ReactionDtos.ReactionView> reactions,
                                        boolean isRecalled, boolean isForwarded,
                                        boolean isBookmarked, ReplyToRef replyTo,
                                        AttachmentRef attachment,
                                        StickerDtos.StickerRef sticker,
                                        ContactRef contact,
                                        com.example.chat.chat.appointment.AppointmentDtos.AppointmentRef appointment,
                                        LocationRef location,
                                        com.example.chat.chat.poll.PollDtos.PollRef poll,
                                        LinkPreviewDtos.LinkPreviewRef linkPreview) {
            // Tin recalled không lộ nội dung qua bất kỳ endpoint nào.
            String safeText = isRecalled ? null : text;
            AttachmentRef safeAttach = isRecalled ? null : attachment;
            StickerDtos.StickerRef safeSticker = isRecalled ? null : sticker;
            ContactRef safeContact = isRecalled ? null : contact;
            com.example.chat.chat.appointment.AppointmentDtos.AppointmentRef safeAppointment = isRecalled ? null : appointment;
            LocationRef safeLocation = isRecalled ? null : location;
            com.example.chat.chat.poll.PollDtos.PollRef safePoll = isRecalled ? null : poll;
            LinkPreviewDtos.LinkPreviewRef safePreview = isRecalled ? null : linkPreview;
            return new MessagePayload("message", contentType, id, from, to,
                    safeText, ts, clientMessageId,
                    reactions == null ? List.of() : reactions,
                    isRecalled, isForwarded, isBookmarked, replyTo,
                    safeAttach, safeSticker, safeContact, safeAppointment, safeLocation, safePoll, null, safePreview, null, null,
                    List.of(), false, null, safeText, null);
        }

        /**
         * Bản copy có gắn tên hiển thị người gửi. Dùng cho payload tin nhắn nhóm
         * trước khi broadcast, để client render preview "&lt;sender&gt;: &lt;text&gt;".
         */
        /** Bản copy đổi phần đính kèm — dùng khi gắn diện lưu trữ của kho (Feature 031). */
        public MessagePayload withAttachment(AttachmentRef attachment) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        /**
         * Bản copy bỏ/đổi trích dẫn trả lời. Dùng khi trích đoạn trỏ tới một tin
         * nằm ngoài phần lịch sử người xem được phép thấy (Feature 029 FR-020).
         */
        public MessagePayload withReplyTo(ReplyToRef replyTo) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        /** Bản copy gắn vai trò người gửi trong nhóm (Feature 029). */
        public MessagePayload withSenderRole(String senderRole) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        public MessagePayload withSenderName(String senderName) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        /**
         * Bản copy gắn avatar người gửi (Feature 032). Đi cặp với
         * {@link #withSenderName(String)} ở tin nhắn nhóm: client cần cả tên lẫn
         * ảnh để dựng thông báo hệ thống ngay khi tin đến.
         */
        public MessagePayload withSenderAvatar(AvatarDto senderAvatar) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        /**
         * Bản copy gắn tham chiếu cuộc gọi (Feature 017). Dùng khi build payload
         * tin nhắn {@code contentType=call} từ metadata đã persist.
         */
        public MessagePayload withCall(com.example.chat.chat.call.CallDtos.CallRef call) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        /**
         * Bản copy gắn thông tin @mention. Dùng trong {@code buildPayload} sau khi
         * dựng payload gốc, đọc từ metadata tin nhắn đã persist.
         */
        /**
         * Bản copy tách văn bản hiển thị trong khung chat khỏi văn bản dùng cho
         * dòng xem trước và thông báo — xem ghi chú ở trường {@code previewText}.
         */
        public MessagePayload withText(String text, String previewText) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, format);
        }

        public MessagePayload withMentions(List<String> mentionedUserIds, boolean mentionsAll) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar,
                    mentionedUserIds == null ? List.of() : mentionedUserIds, mentionsAll,
                    senderRole, previewText, format);
        }

        /** Bản copy gắn định dạng chữ (Feature 040). Tin thu hồi không bao giờ mang định dạng. */
        public MessagePayload withFormat(TextFormatDto format) {
            return new MessagePayload(type, contentType, id, from, to, text, ts,
                    clientMessageId, reactions, isRecalled, isForwarded, isBookmarked,
                    replyTo, attachment, sticker, contact, appointment, location, poll, call, linkPreview,
                    senderName, senderAvatar, mentionedUserIds, mentionsAll, senderRole,
                    previewText, isRecalled ? null : format);
        }
    }

    public record HistoryResponse(
            List<MessagePayload> items,
            List<PinDtos.PinEventDto> pinEvents,
            String nextBefore,
            boolean hasMore
    ) {}

    /**
     * Feature 017 — Helper build {@link LinkPreviewDtos.LinkPreviewRef} từ
     * 4 cột link_* của entity. Trả {@code null} khi tin không có link preview
     * (chưa fetch hoặc fetch lỗi). Có {@code firstUrl} để client luôn biết
     * URL gốc kể cả khi metadata rỗng.
     */
    public static LinkPreviewDtos.LinkPreviewRef linkPreviewRefOf(
            String firstUrl, String title, String description,
            String imageUrl, String siteName) {
        if (firstUrl == null) return null;
        boolean hasMeta = title != null || description != null
                || imageUrl != null || siteName != null;
        if (!hasMeta) return null;
        return new LinkPreviewDtos.LinkPreviewRef(
                firstUrl, title, description, imageUrl, siteName);
    }
}
