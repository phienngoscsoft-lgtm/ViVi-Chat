package com.example.chat.chat.mydocuments;

import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import org.springframework.stereotype.Service;

import java.util.List;

/**
 * Feature 031 — Điểm DUY NHẤT sinh dòng {@code my_document_items}.
 *
 * <p>Hai đường đưa nội dung vào kho (gửi thẳng và lưu từ hội thoại khác) đều đi
 * qua đây, để luật "cái gì chiếm dung lượng" và luật phân loại diện lưu trữ chỉ
 * có một bản.
 *
 * <p>Tin không có file thì không sinh dòng: văn bản, liên kết, sticker, vị trí
 * chiếm phần lưu trữ không đáng kể so với file, nên không tính vào hạn mức.
 */
@Service
public class MyDocumentsItemWriter {

    private final MyDocumentsItemRepository itemRepo;
    private final AttachmentRepository attachmentRepo;
    private final MessageRepository messageRepo;
    private final MyDocumentsStorageClassifier classifier;

    public MyDocumentsItemWriter(MyDocumentsItemRepository itemRepo,
                                 AttachmentRepository attachmentRepo,
                                 MessageRepository messageRepo,
                                 MyDocumentsStorageClassifier classifier) {
        this.itemRepo = itemRepo;
        this.attachmentRepo = attachmentRepo;
        this.messageRepo = messageRepo;
        this.classifier = classifier;
    }

    /** Ghi mục cho một tin vừa vào kho. Không làm gì nếu tin không mang file. */
    public void record(MessageEntity message, String ownerId) {
        var kind = MyDocumentsItemEntity.Kind.fromContentType(message.getContentType());
        if (kind == null) {
            return;
        }
        String attachmentId = message.getAttachmentId();
        if (attachmentId == null || attachmentId.isBlank()) {
            // Tin cũ chưa backfill attachment_id: không đo được kích thước thật
            // nên không tính vào hạn mức, thay vì đoán một con số.
            return;
        }
        var attachment = attachmentRepo.findById(attachmentId).orElse(null);
        if (attachment == null) {
            return;
        }

        // FR-009 — Diện lưu trữ quyết định NGAY tại thời điểm vào kho; thêm sau
        // thì không có cách nào biết lúc đó kho đã đầy hay chưa.
        var classification = classifier.classify(ownerId, message.getCreatedAt());

        itemRepo.save(new MyDocumentsItemEntity(
                message.getId(),
                ownerId,
                message.getConversationId(),
                attachmentId,
                attachment.getSizeBytes(),
                kind,
                classification.storageClass(),
                classification.expiresAt(),
                message.getCreatedAt()));
    }

    /** Ghi mục cho một loạt tin vừa được sao chép vào kho. */
    public void recordAll(List<String> messageIds, String ownerId) {
        if (messageIds.isEmpty()) {
            return;
        }
        for (MessageEntity message : messageRepo.jdbcFindAllById(messageIds)) {
            record(message, ownerId);
        }
    }
}
