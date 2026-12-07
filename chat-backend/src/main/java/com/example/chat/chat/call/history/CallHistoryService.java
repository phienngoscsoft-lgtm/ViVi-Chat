package com.example.chat.chat.call.history;

import com.example.chat.common.ApiException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.format.DateTimeParseException;
import java.util.Base64;
import java.util.List;

/** Lịch sử cuộc gọi của một người, gom từ mọi hội thoại (tab "Cuộc gọi" kiểu Viber). */
@Service
public class CallHistoryService {

    static final int DEFAULT_LIMIT = 30;
    static final int MAX_LIMIT = 100;
    private static final String CURSOR_SEPARATOR = "|";

    private final CallHistoryRepository repository;

    public CallHistoryService(CallHistoryRepository repository) {
        this.repository = repository;
    }

    /** @param nextCursor null khi đã hết lịch sử */
    public record CallHistoryPage(List<CallHistoryItem> items, String nextCursor) {}

    @Transactional(readOnly = true)
    public CallHistoryPage listForUser(String userId, Integer limit, String cursor) {
        int pageSize = clampLimit(limit);
        Cursor position = Cursor.decode(cursor);
        List<CallHistoryRow> rows = repository.findPageForUser(
                userId, position.startedAt(), position.callId(), pageSize);
        List<CallHistoryItem> items = rows.stream().map(row -> CallHistoryItem.of(row, userId)).toList();
        String next = rows.size() < pageSize ? null : Cursor.after(rows.get(rows.size() - 1)).encode();
        return new CallHistoryPage(items, next);
    }

    private static int clampLimit(Integer limit) {
        if (limit == null) {
            return DEFAULT_LIMIT;
        }
        return Math.max(1, Math.min(limit, MAX_LIMIT));
    }

    /** Con trỏ mờ (base64url) để client không phụ thuộc vào cách sắp xếp bên trong. */
    record Cursor(Instant startedAt, String callId) {

        private static final Cursor FIRST_PAGE = new Cursor(null, null);

        static Cursor after(CallHistoryRow row) {
            return new Cursor(row.getStartedAt(), row.getCallId());
        }

        String encode() {
            String raw = startedAt + CURSOR_SEPARATOR + callId;
            return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.getBytes(StandardCharsets.UTF_8));
        }

        static Cursor decode(String cursor) {
            if (cursor == null || cursor.isBlank()) {
                return FIRST_PAGE;
            }
            try {
                String raw = new String(Base64.getUrlDecoder().decode(cursor), StandardCharsets.UTF_8);
                int separator = raw.indexOf(CURSOR_SEPARATOR);
                if (separator <= 0 || separator == raw.length() - 1) {
                    throw invalidCursor();
                }
                return new Cursor(Instant.parse(raw.substring(0, separator)), raw.substring(separator + 1));
            } catch (IllegalArgumentException | DateTimeParseException e) {
                throw invalidCursor();
            }
        }

        private static ApiException invalidCursor() {
            return ApiException.badRequest("INVALID_CURSOR", "Con trỏ phân trang không hợp lệ");
        }
    }
}
