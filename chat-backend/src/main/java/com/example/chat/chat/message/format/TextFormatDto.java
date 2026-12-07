package com.example.chat.chat.message.format;

import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Size;

import java.util.List;

/**
 * Feature 040 — Định dạng chữ trên REST (request gửi tin và payload tin nhắn).
 *
 * <p>Ở chiều VÀO, mọi trường đều có thể sai (client cũ/mới lệch phiên bản, hoặc tin
 * dựng tay) nên kiểu là chuỗi/số thô — giá trị lạ bị {@link TextFormatSanitizer} bỏ
 * âm thầm thay vì làm hỏng cả tin bằng lỗi parse JSON. {@code @Size} chỉ chặn payload
 * khổng lồ trước khi vào sanitizer; giới hạn nghiệp vụ là {@link MessageFormatProperties}.
 *
 * <p>Xem {@code specs/040-rich-text-formatting/contracts/message-format-api.yaml}.
 */
@JsonInclude(JsonInclude.Include.NON_EMPTY)
public record TextFormatDto(
        Integer v,
        @Valid @Size(max = MAX_RAW_ITEMS) List<SpanDto> spans,
        @Valid @Size(max = MAX_RAW_ITEMS) List<ListLineDto> lists
) {
    /** Trần thô chống payload khổng lồ — gấp 4 lần trần nghiệp vụ mặc định. */
    static final int MAX_RAW_ITEMS = 2000;
    private static final int MAX_CODE_LENGTH = 16;

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SpanDto(
            Integer s,
            Integer e,
            Boolean b,
            Boolean i,
            Boolean u,
            Boolean st,
            Boolean code,
            @Size(max = MAX_CODE_LENGTH) String size,
            @Size(max = MAX_CODE_LENGTH) String color
    ) {}

    public record ListLineDto(
            Integer line,
            @Size(max = MAX_CODE_LENGTH) String type,
            Integer level
    ) {}

    /** Chiều RA: định dạng đã lưu → DTO. {@code null} vào thì {@code null} ra. */
    public static TextFormatDto from(MessageTextFormat format) {
        if (format == null) return null;
        var spans = format.spans().stream()
                .map(span -> new SpanDto(span.s(), span.e(), span.b(), span.i(), span.u(),
                        span.st(), span.code(),
                        span.size() == null ? null : span.size().code(),
                        span.color() == null ? null : span.color().code()))
                .toList();
        var lists = format.lists().stream()
                .map(line -> new ListLineDto(line.line(), line.type().code(), line.level()))
                .toList();
        return new TextFormatDto(format.v(), spans, lists);
    }
}
