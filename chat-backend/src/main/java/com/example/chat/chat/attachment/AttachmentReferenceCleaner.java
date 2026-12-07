package com.example.chat.chat.attachment;

import com.example.chat.chat.message.MessageEntity;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * Feature 016 (FR-010) / Feature 031 (FR-024) — Quy tắc "chỉ xoá file khi không
 * còn tin nhắn nào tham chiếu".
 *
 * <p>Tách khỏi {@code MessageGcJob} ở feature 031 vì có ba nguồn xoá cần đúng
 * cùng một quy tắc: dọn tin soft-deleted quá hạn, người dùng xoá mục trong kho,
 * và job dọn nội dung lưu tạm hết hạn. Chép quy tắc này ra ba bản là chép một
 * quy tắc an toàn dữ liệu — bản nào lệch thì hậu quả là mất file của người dùng
 * ở một hội thoại khác.
 */
@Component
public class AttachmentReferenceCleaner {

    private static final Logger log = LoggerFactory.getLogger(AttachmentReferenceCleaner.class);

    private final AttachmentRepository attachmentRepo;
    private final StorageClient storage;
    private final String publicBaseUrl;

    public AttachmentReferenceCleaner(AttachmentRepository attachmentRepo,
                                      StorageClient storage,
                                      @Value("${app.storage.public-base-url}") String publicBaseUrl) {
        this.attachmentRepo = attachmentRepo;
        this.storage = storage;
        this.publicBaseUrl = publicBaseUrl;
    }

    /**
     * Xoá object + đánh dấu attachment DELETED, CHỈ KHI {@code message} là tin
     * cuối cùng tham chiếu nó. Tính cả tin soft-deleted chưa purge — object phải
     * sống tới khi tin cuối cùng bị xoá cứng.
     *
     * <p>Tin cũ chưa backfill (chỉ có {@code attachment_url}) giữ hành vi cũ:
     * derive object key từ URL rồi xoá.
     */
    public void cleanupAttachmentOf(MessageEntity message) {
        String attachmentId = message.getAttachmentId();
        if (attachmentId != null && !attachmentId.isBlank()) {
            long otherRefs = attachmentRepo.countMessagesReferencingExcluding(
                    attachmentId, message.getId());
            if (otherRefs > 0) {
                log.debug("Giữ object của attachment {} — còn {} tin nhắn khác tham chiếu",
                        attachmentId, otherRefs);
                return;
            }
            attachmentRepo.findById(attachmentId).ifPresent(this::deleteObjectOf);
            return;
        }

        deleteLegacyObjectByUrl(message);
    }

    /**
     * Xoá object + đánh dấu row DELETED, KHÔNG kiểm tham chiếu. Chỉ gọi khi
     * caller đã tự xác định không còn ai dùng file — ví dụ dọn mục mồ côi trong
     * kho cá nhân, nơi tin nhắn tương ứng đã biến mất nên không có gì để đếm.
     */
    public void deleteObjectOf(AttachmentEntity attachment) {
        storage.delete(attachment.getObjectKey());
        attachment.setStatus(AttachmentEntity.Status.DELETED);
        attachmentRepo.save(attachment);
        log.info("Đã xóa file đính kèm khỏi storage: objectKey={}", attachment.getObjectKey());
    }

    /** Nhánh tin cũ chưa backfill {@code attachment_id}: chỉ có URL công khai. */
    private void deleteLegacyObjectByUrl(MessageEntity message) {
        String attachmentUrl = message.getAttachmentUrl();
        if (attachmentUrl != null && !attachmentUrl.isBlank()) {
            String prefix = publicBaseUrl + "/";
            if (attachmentUrl.startsWith(prefix)) {
                String objectKey = attachmentUrl.substring(prefix.length());
                if (!objectKey.isBlank()) {
                    storage.delete(objectKey);
                    log.info("Đã xóa file đính kèm khỏi storage: objectKey={}", objectKey);
                }
            }
        }
    }
}
