package com.example.chat.chat.message;

import com.example.chat.chat.attachment.AttachmentUrlSigner;
import com.example.chat.chat.dm.DmDtos;
import org.springframework.stereotype.Component;

/**
 * Feature 016 — Dựng {@link DmDtos.AttachmentRef} (payload) từ metadata tin
 * nhắn, ký presigned GET tại chỗ. Dùng chung cho mọi nơi serialize tin nhắn
 * (MessageService.buildPayload, PinService, BookmarkService) để link tải luôn
 * tươi và nhất quán (FR-013/FR-016).
 */
@Component
public class AttachmentPayloadBuilder {

    private final AttachmentUrlSigner urlSigner;

    public AttachmentPayloadBuilder(AttachmentUrlSigner urlSigner) {
        this.urlSigner = urlSigner;
    }

    /** Trả {@code null} khi tin không đính kèm. */
    public DmDtos.AttachmentRef refOf(MessageEntity m) {
        String objectKey = m.getAttachmentObjectKey();
        if (objectKey == null && m.getAttachmentUrl() == null) {
            return null;
        }

        String url;
        Long urlExpiresAt = null;
        if (objectKey != null) {
            var signed = urlSigner.sign(objectKey);
            url = signed.url();
            urlExpiresAt = signed.expiresAt().toEpochMilli();
        } else {
            // Tin legacy chưa backfill (không suy được object key từ URL cũ) —
            // trả URL gốc để client vẫn render; sẽ hỏng nếu bucket đã khoá,
            // nhưng backfill V41 đảm bảo nhánh này không còn dữ liệu.
            url = m.getAttachmentUrl();
        }

        return new DmDtos.AttachmentRef(
                m.getAttachmentId(),
                url,
                urlExpiresAt,
                m.getAttachmentMime(),
                m.getAttachmentSize() != null ? m.getAttachmentSize() : 0L,
                m.getAttachmentName(),
                m.getAttachmentWidth(),
                m.getAttachmentHeight(),
                m.getAttachmentDurationMs(),
                // Diện lưu trữ do tầng kho cá nhân gắn thêm (withStorage) — ở
                // đây luôn null vì builder này dùng chung cho mọi hội thoại.
                null,
                null);
    }
}
