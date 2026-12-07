package com.example.chat.chat.conversation.media;

import java.util.List;
import java.util.Map;

/**
 * Feature 031 — Nguồn nhãn diện lưu trữ cho các tab kho lưu trữ.
 *
 * <p>Interface nằm ở phía <i>dùng</i> (media) còn cài đặt nằm ở phía <i>biết</i>
 * (mydocuments), để hướng phụ thuộc vẫn là {@code mydocuments → conversation}
 * chứ không thành vòng. Hội thoại 1-1 và nhóm không có nhãn nào — bản đồ trả về
 * rỗng, và DTO giữ nguyên hai trường null (FR-028).
 */
public interface MessageStorageLabelSource {

    record StorageLabel(String storageClass, Long expiresAt) {}

    Map<String, StorageLabel> labelsFor(List<String> messageIds);
}
