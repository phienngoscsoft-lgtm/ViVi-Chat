package com.example.chat.chat.mydocuments;

import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.forward.ForwardService;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/**
 * Feature 030 — Lưu tin nhắn từ hội thoại bất kỳ vào kho cá nhân.
 *
 * <p>Lưu là SAO CHÉP, không phải tham chiếu: bản trong kho sống độc lập với tin
 * gốc, nên tin gốc bị thu hồi hay cả hội thoại bị xoá đều không ảnh hưởng
 * (FR-009). Phần sao chép ủy quyền cho
 * {@link ForwardService#copyIntoConversation} để năm quy tắc nghiệp vụ của
 * chuyển tiếp không bị nhân bản sang đây.
 */
@Service
public class MyDocumentsSaveService {

    /**
     * Loại nội dung không lưu vào kho được (FR-011).
     *
     * <p>Đây là luật RIÊNG của kho, khác luật chuyển tiếp — chuyển tiếp vẫn chia
     * sẻ được bình chọn (dạng tham chiếu tới bản gốc). Lưu một bình chọn vào kho
     * thì phiếu và quyền bỏ phiếu vẫn thuộc hội thoại gốc, nên bản trong kho sẽ
     * chết theo hội thoại gốc — đúng thứ FR-009 hứa là không xảy ra.
     *
     * <p>Nhắc hẹn đã bị chặn sẵn ở lõi chuyển tiếp, không cần lặp ở đây.
     */
    private static final Set<String> NOT_SAVABLE_CONTENT_TYPES = Set.of(
            MessageContentType.SYSTEM,
            MessageContentType.CALL,
            MessageContentType.POLL);

    private final MyDocumentsProvisioningService provisioningService;
    private final ForwardService forwardService;
    private final MessageRepository messageRepo;
    private final MyDocumentsItemWriter itemWriter;

    public MyDocumentsSaveService(MyDocumentsProvisioningService provisioningService,
                                  ForwardService forwardService,
                                  MessageRepository messageRepo,
                                  MyDocumentsItemWriter itemWriter) {
        this.provisioningService = provisioningService;
        this.forwardService = forwardService;
        this.messageRepo = messageRepo;
        this.itemWriter = itemWriter;
    }

    @Transactional
    public MyDocumentsDtos.SaveResponse save(String callerId, MyDocumentsDtos.SaveRequest req) {
        rejectNotSavableContent(req.messageIds());

        var store = provisioningService.getOrCreate(callerId);
        var forwarded = forwardService.copyIntoConversation(
                callerId, req.messageIds(), store.getId(),
                ChannelNames.self(callerId), req.clientBatchId());

        // Feature 031 — Bản sao trong kho dùng CHUNG attachment với tin gốc
        // (030 INV-06), nên mục ghi ở đây chỉ đo dung lượng phía kho; vòng đời
        // của file vẫn do số tin còn tham chiếu quyết định.
        itemWriter.recordAll(
                forwarded.created().stream().map(entry -> entry.messageId()).toList(),
                callerId);

        var saved = new ArrayList<MyDocumentsDtos.SavedItem>(forwarded.created().size());
        for (var entry : forwarded.created()) {
            saved.add(new MyDocumentsDtos.SavedItem(
                    entry.messageId(), entry.conversationId(), entry.forwardedFromMessageId()));
        }
        return new MyDocumentsDtos.SaveResponse(forwarded.batchId(), saved);
    }

    /**
     * Chặn TRƯỚC khi vào lõi sao chép, để một tin không hợp lệ thì cả batch không
     * tạo ra gì. Quyền đọc các tin này do lõi kiểm — ở đây chỉ xét loại nội dung,
     * nên không lộ thông tin gì về tin mà caller không được thấy.
     */
    private void rejectNotSavableContent(List<String> messageIds) {
        var loaded = messageRepo.jdbcFindAllById(messageIds);
        for (MessageEntity message : loaded) {
            if (NOT_SAVABLE_CONTENT_TYPES.contains(message.getContentType())) {
                throw ApiException.badRequest("SAVE_NOT_SUPPORTED",
                        "Không thể lưu nội dung này vào My Documents: " + message.getId());
            }
        }
    }
}
