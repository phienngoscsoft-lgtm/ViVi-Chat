package com.example.chat.chat.conversation.media;

import com.example.chat.common.ApiException;

import java.util.Arrays;
import java.util.stream.Collectors;

/**
 * Feature 030 — Nhóm loại tệp cho bộ lọc "Loại tệp" ở tab Tệp của kho lưu trữ.
 *
 * <p>Phân nhóm theo ĐUÔI TỆP chứ không theo mime: mime của tệp tải lên rất hay
 * là {@code application/octet-stream}, còn đuôi thì luôn có và cũng chính là thứ
 * người dùng nhìn thấy trong danh sách.
 *
 * <p>Điều kiện SQL sinh từ hằng trong enum này, không bao giờ từ chuỗi người
 * dùng gửi lên — {@code ConversationMediaService.fetchRows} nối thẳng đoạn lọc
 * vào câu native query.
 */
public enum ConversationFileType {

    ALL(),
    DOCUMENT("doc", "docx", "txt", "rtf", "odt", "pages"),
    SPREADSHEET("xls", "xlsx", "csv", "ods", "numbers"),
    PRESENTATION("ppt", "pptx", "odp", "key"),
    PDF("pdf"),
    ARCHIVE("zip", "rar", "7z", "tar", "gz"),

    /**
     * Mọi thứ không rơi vào nhóm nào ở trên — kể cả tệp không có tên, vì không
     * đoán được đuôi thì cũng không xếp được vào nhóm nào.
     */
    OTHER();

    private final String[] extensions;

    ConversationFileType(String... extensions) {
        this.extensions = extensions;
    }

    /**
     * Đoạn {@code AND (...)} nối vào mệnh đề WHERE, hoặc chuỗi rỗng khi không
     * cần lọc thêm.
     */
    public String sqlFragment() {
        return switch (this) {
            case ALL -> "";
            case OTHER -> " AND NOT (" + knownExtensionsCondition() + ")";
            default -> " AND (" + extensionsCondition(extensions) + ")";
        };
    }

    /** Chấp nhận cả chữ hoa lẫn chữ thường; bỏ trống nghĩa là không lọc. */
    public static ConversationFileType parse(String raw) {
        if (raw == null || raw.isBlank()) {
            return ALL;
        }
        try {
            return valueOf(raw.trim().toUpperCase());
        } catch (IllegalArgumentException e) {
            throw ApiException.badRequest("VALIDATION_FAILED", "Loại tệp không hợp lệ: " + raw);
        }
    }

    private static String knownExtensionsCondition() {
        return Arrays.stream(values())
                .filter(type -> type.extensions.length > 0)
                .map(type -> extensionsCondition(type.extensions))
                .collect(Collectors.joining(" OR "));
    }

    /**
     * Tên tệp nằm trong cột JSONB {@code messages.metadata}, không phải cột
     * riêng. {@code coalesce} để tệp không có tên vẫn so sánh được (và rơi vào
     * nhóm {@link #OTHER}) thay vì thành NULL làm hỏng cả mệnh đề NOT.
     */
    private static String extensionsCondition(String[] extensions) {
        return Arrays.stream(extensions)
                .map(ext -> "coalesce(m.metadata->>'attachment_name', '') ILIKE '%." + ext + "'")
                .collect(Collectors.joining(" OR "));
    }
}
