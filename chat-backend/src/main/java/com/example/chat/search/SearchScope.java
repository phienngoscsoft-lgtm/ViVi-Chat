package com.example.chat.search;

/**
 * Phạm vi kết quả search. Tương ứng với các tab Zalo-style trên client:
 * <ul>
 *   <li>{@link #ALL} — tab "Tất cả": trả contacts (giới hạn nhỏ) + messages (giới hạn nhỏ).</li>
 *   <li>{@link #CONTACTS} — tab "Liên hệ": chỉ contacts.</li>
 *   <li>{@link #MESSAGES} — tab "Tin nhắn": chỉ messages.</li>
 * </ul>
 * Tab "File" client tự xử lý bằng empty state (app chưa hỗ trợ attachment) nên không
 * cần scope riêng ở server.
 */
public enum SearchScope {
    ALL, CONTACTS, MESSAGES, FILES;

    static SearchScope parse(String raw) {
        if (raw == null || raw.isBlank()) return ALL;
        return switch (raw.trim().toLowerCase()) {
            case "all" -> ALL;
            case "contacts" -> CONTACTS;
            case "messages" -> MESSAGES;
            case "files" -> FILES;
            default -> ALL;
        };
    }
}
