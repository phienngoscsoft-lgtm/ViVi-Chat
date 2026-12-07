package com.example.chat.chat.message.format;

import com.example.chat.chat.message.MessagePreviewText;
import com.example.chat.chat.message.format.MessageTextFormat.ListLine;
import com.example.chat.chat.message.format.MessageTextFormat.ListType;
import com.example.chat.chat.message.format.MessageTextFormat.Span;
import com.example.chat.chat.message.format.MessageTextFormat.TextColor;
import com.example.chat.chat.message.format.MessageTextFormat.TextSize;
import com.example.chat.common.ApiException;
import org.springframework.stereotype.Component;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Objects;

/**
 * Feature 040 — Lọc định dạng client gửi lên trước khi lưu (FR-020, FR-021).
 *
 * <p>Nguyên tắc: phần định dạng sai KHÔNG BAO GIỜ làm mất chữ. Đoạn/dòng sai bị bỏ
 * âm thầm (client lệch phiên bản vẫn gửi được tin); chỉ khối lượng vượt trần mới bị
 * từ chối, vì đó là dấu hiệu tin dựng tay nhằm làm treo máy người nhận.
 *
 * <p>Không sửa chữ của tin, không kiểm tiền tố danh sách có khớp chữ hay không —
 * client vẽ dòng lệch như chữ thường (data-model §1.2).
 */
@Component
public class TextFormatSanitizer {

    private final MessageFormatProperties properties;

    public TextFormatSanitizer(MessageFormatProperties properties) {
        this.properties = properties;
    }

    /**
     * @return định dạng sạch để lưu, hoặc {@code null} khi không có gì cần lưu
     * @throws ApiException {@code FORMAT_TOO_LARGE} khi vượt trần cấu hình
     */
    public MessageTextFormat sanitize(TextFormatDto requested, String text) {
        if (requested == null || text == null || text.isBlank()) return null;
        if (!Objects.equals(requested.v(), MessageTextFormat.CURRENT_VERSION)) return null;

        List<TextFormatDto.SpanDto> rawSpans = requested.spans() == null ? List.of() : requested.spans();
        List<TextFormatDto.ListLineDto> rawLists = requested.lists() == null ? List.of() : requested.lists();
        rejectIfTooLarge(rawSpans.size(), rawLists.size());

        List<Span> spans = sanitizeSpans(rawSpans, text);
        List<ListLine> lists = sanitizeListLines(rawLists, text);
        if (!spans.isEmpty() || !lists.isEmpty()) {
            return new MessageTextFormat(MessageTextFormat.CURRENT_VERSION, spans, lists);
        }
        // Định dạng rỗng chỉ còn ý nghĩa "đừng hiểu cặp dấu trong chữ là định dạng" —
        // chữ không có cặp dấu nào thì lưu cũng như không.
        return MessagePreviewText.containsInlineFormatting(text)
                ? MessageTextFormat.keepLiteralDelimiters()
                : null;
    }

    private void rejectIfTooLarge(int spanCount, int listLineCount) {
        if (spanCount > properties.maxSpans() || listLineCount > properties.maxListLines()) {
            throw ApiException.badRequest("FORMAT_TOO_LARGE",
                    "Tin nhắn có quá nhiều định dạng");
        }
    }

    private static List<Span> sanitizeSpans(List<TextFormatDto.SpanDto> rawSpans, String text) {
        List<Span> candidates = rawSpans.stream()
                .filter(Objects::nonNull)
                .map(raw -> toSpanOrNull(raw, text))
                .filter(Objects::nonNull)
                .sorted(Comparator.comparingInt(Span::s))
                .toList();
        List<Span> kept = new ArrayList<>(candidates.size());
        int previousEnd = 0;
        for (Span span : candidates) {
            // Đoạn chồng lên đoạn trước: client đúng không bao giờ gửi như vậy, giữ
            // đoạn đến trước là đủ để chữ vẫn có kiểu hợp lý.
            if (span.s() < previousEnd) continue;
            kept.add(span);
            previousEnd = span.e();
        }
        return kept;
    }

    private static Span toSpanOrNull(TextFormatDto.SpanDto raw, String text) {
        if (raw.s() == null || raw.e() == null) return null;
        int start = raw.s();
        int end = raw.e();
        if (start < 0 || end > text.length() || start >= end) return null;
        if (splitsSurrogatePair(text, start) || splitsSurrogatePair(text, end)) return null;

        var span = new Span(start, end,
                trueOrNull(raw.b()), trueOrNull(raw.i()), trueOrNull(raw.u()),
                trueOrNull(raw.st()), trueOrNull(raw.code()),
                TextSize.fromJson(raw.size()), TextColor.fromJson(raw.color()));
        return span.hasAnyStyle() ? span : null;
    }

    /** Ranh giới rơi giữa một emoji (cặp surrogate) thì vẽ ra nửa ký tự hỏng. */
    private static boolean splitsSurrogatePair(String text, int boundary) {
        return boundary > 0 && boundary < text.length()
                && Character.isHighSurrogate(text.charAt(boundary - 1))
                && Character.isLowSurrogate(text.charAt(boundary));
    }

    private static Boolean trueOrNull(Boolean flag) {
        return Boolean.TRUE.equals(flag) ? Boolean.TRUE : null;
    }

    private static List<ListLine> sanitizeListLines(List<TextFormatDto.ListLineDto> rawLists, String text) {
        int lineCount = (int) text.chars().filter(ch -> ch == '\n').count() + 1;
        var seenLines = new HashSet<Integer>();
        return rawLists.stream()
                .filter(Objects::nonNull)
                .map(raw -> toListLineOrNull(raw, lineCount))
                .filter(Objects::nonNull)
                .sorted(Comparator.comparingInt(ListLine::line))
                .filter(line -> seenLines.add(line.line()))
                .toList();
    }

    private static ListLine toListLineOrNull(TextFormatDto.ListLineDto raw, int lineCount) {
        if (raw.line() == null || raw.level() == null) return null;
        ListType type = ListType.fromJson(raw.type());
        if (type == null) return null;
        int line = raw.line();
        int level = raw.level();
        if (line < 0 || line >= lineCount) return null;
        if (level < ListLine.MIN_LEVEL || level > ListLine.MAX_LEVEL) return null;
        return new ListLine(line, type, level);
    }
}
