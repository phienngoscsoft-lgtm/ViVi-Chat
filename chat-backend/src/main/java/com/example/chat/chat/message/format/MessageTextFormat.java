package com.example.chat.chat.message.format;

import com.fasterxml.jackson.annotation.JsonCreator;
import com.fasterxml.jackson.annotation.JsonIgnore;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonValue;

import java.io.Serializable;
import java.util.Arrays;
import java.util.List;
import java.util.Optional;

/**
 * Feature 040 — Định dạng của phần chữ một tin nhắn, ĐÃ qua {@link TextFormatSanitizer}.
 *
 * <p>Chữ của tin ({@code messages.text}) luôn là chữ thuần — kể cả ký hiệu đầu dòng
 * danh sách, vốn là chữ thật — nên tìm kiếm, xem trước, thông báo và app bản cũ đọc
 * thẳng {@code text} mà không cần biết tới đối tượng này. Đối tượng chỉ mô tả kiểu
 * chữ gắn theo vị trí (UTF-16 code unit — cùng đơn vị với {@code String} của Java và
 * Dart) và dòng nào là mục danh sách.
 *
 * <p>Sự có mặt của nó (kể cả khi rỗng) báo cho client: KHÔNG áp luật cặp dấu
 * {@code *…*} cũ lên chữ của tin này.
 *
 * @param v     phiên bản định dạng — {@link #CURRENT_VERSION}
 * @param spans đoạn kiểu chữ, không chồng nhau, tăng dần theo vị trí
 * @param lists dòng là mục danh sách, tăng dần theo số dòng
 */
@JsonInclude(JsonInclude.Include.NON_EMPTY)
// Đọc lại jsonb đã lưu: trường lạ (phiên bản sau thêm) không được làm hỏng cả metadata.
@JsonIgnoreProperties(ignoreUnknown = true)
public record MessageTextFormat(int v, List<Span> spans, List<ListLine> lists) implements Serializable {

    public static final int CURRENT_VERSION = 1;

    public MessageTextFormat {
        spans = spans == null ? List.of() : List.copyOf(spans);
        lists = lists == null ? List.of() : List.copyOf(lists);
    }

    /** Định dạng rỗng — chỉ để đánh dấu "giữ nguyên dấu thô trong chữ". */
    public static MessageTextFormat keepLiteralDelimiters() {
        return new MessageTextFormat(CURRENT_VERSION, List.of(), List.of());
    }

    @JsonIgnore
    public boolean isEmpty() {
        return spans.isEmpty() && lists.isEmpty();
    }

    /**
     * Một đoạn chữ liên tục mang một bộ kiểu. Cờ {@code false} được lưu là
     * {@code null} để JSON gọn.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    @JsonIgnoreProperties(ignoreUnknown = true)
    public record Span(int s, int e,
                       Boolean b, Boolean i, Boolean u, Boolean st, Boolean code,
                       TextSize size, TextColor color) implements Serializable {

        @JsonIgnore
        public boolean hasAnyStyle() {
            return Boolean.TRUE.equals(b) || Boolean.TRUE.equals(i) || Boolean.TRUE.equals(u)
                    || Boolean.TRUE.equals(st) || Boolean.TRUE.equals(code)
                    || size != null || color != null;
        }
    }

    /** Dòng thứ {@code line} (tách theo {@code \n}) là mục danh sách cấp {@code level}. */
    @JsonIgnoreProperties(ignoreUnknown = true)
    public record ListLine(int line, ListType type, int level) implements Serializable {
        public static final int MIN_LEVEL = 1;
        public static final int MAX_LEVEL = 3;
    }

    /** Cỡ chữ theo bậc; không có = Thường. Client tự quy ra cỡ thật theo nơi vẽ. */
    public enum TextSize implements Coded {
        SMALL("sm"), LARGE("lg"), EXTRA_LARGE("xl");

        private final String code;

        TextSize(String code) { this.code = code; }

        @JsonValue
        @Override
        public String code() { return code; }

        @JsonCreator
        public static TextSize fromJson(String code) { return Coded.find(values(), code).orElse(null); }
    }

    /**
     * Màu chữ theo TÊN, không theo mã màu: client quy ra màu thật theo giao diện
     * sáng/tối và phía bong bóng, nên không ai giấu được chữ bằng màu trùng nền.
     */
    public enum TextColor implements Coded {
        RED("red"), ORANGE("orange"), YELLOW("yellow"), GREEN("green"), BLUE("blue"), PURPLE("purple");

        private final String code;

        TextColor(String code) { this.code = code; }

        @JsonValue
        @Override
        public String code() { return code; }

        @JsonCreator
        public static TextColor fromJson(String code) { return Coded.find(values(), code).orElse(null); }
    }

    public enum ListType implements Coded {
        BULLET("bullet"), ORDERED("ordered");

        private final String code;

        ListType(String code) { this.code = code; }

        @JsonValue
        @Override
        public String code() { return code; }

        @JsonCreator
        public static ListType fromJson(String code) { return Coded.find(values(), code).orElse(null); }
    }

    /**
     * Enum có mã JSON riêng. Mã lạ đọc ra {@code null} thay vì ném lỗi: một giá trị
     * hỏng trong jsonb không được làm hỏng cả metadata (mất luôn tham chiếu tệp).
     */
    interface Coded {
        String code();

        static <E extends Coded> Optional<E> find(E[] values, String code) {
            if (code == null) return Optional.empty();
            return Arrays.stream(values).filter(value -> value.code().equals(code)).findFirst();
        }
    }
}
