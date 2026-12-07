package com.example.chat.chat.mydocuments;

import com.example.chat.chat.conversation.media.MessageStorageLabelSource;
import org.springframework.stereotype.Component;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Feature 031 — Cài đặt nguồn nhãn diện lưu trữ cho các tab kho lưu trữ.
 *
 * <p>Không cần kiểm hội thoại có phải kho hay không: bảng {@code my_document_items}
 * chỉ chứa mục của kho cá nhân, nên tin ở hội thoại khác đơn giản là không có
 * dòng nào khớp.
 */
@Component
public class MyDocumentsStorageLabelProvider implements MessageStorageLabelSource {

    private final MyDocumentsItemRepository itemRepo;

    public MyDocumentsStorageLabelProvider(MyDocumentsItemRepository itemRepo) {
        this.itemRepo = itemRepo;
    }

    @Override
    public Map<String, StorageLabel> labelsFor(List<String> messageIds) {
        if (messageIds.isEmpty()) {
            return Map.of();
        }
        var labels = new HashMap<String, StorageLabel>();
        for (MyDocumentsItemEntity item : itemRepo.findAllById(messageIds)) {
            labels.put(item.getMessageId(), new StorageLabel(
                    item.getStorageClass().name(),
                    item.getExpiresAt() == null ? null : item.getExpiresAt().toEpochMilli()));
        }
        return labels;
    }
}
