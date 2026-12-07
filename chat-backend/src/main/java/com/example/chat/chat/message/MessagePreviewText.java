package com.example.chat.chat.message;

import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Nguồn chân lý DUY NHẤT cho đoạn text mô tả ngắn một tin nhắn khi không thể
 * hiển thị nguyên nội dung: nội dung push và snippet trích dẫn của tin trả lời.
 *
 * <p>Tin có text thì lấy text; tin media/sticker/danh thiếp… không có text nên
 * phải quy về một nhãn loại (`[Hình ảnh]`, `[Tài liệu] a.pdf`) — nếu không, chỗ
 * hiển thị chỉ còn một khoảng trống.
 *
 * <p>Text được bóc dấu định dạng inline (`*đậm*`, `_nghiêng_`…): những chỗ tiêu
 * thụ chuỗi này đều là văn bản thuần không dựng rich text được, nên dấu phân
 * cách sẽ lộ ra như rác chữ.
 */
public final class MessagePreviewText {

    /** Nhãn loại cho tin file — đứng trước tên file ("[Tài liệu] a.pdf") và là fallback khi không có tên. */
    private static final String FILE_LABEL = "[Tài liệu]";

    private static final int MAX_FILE_NAME_LENGTH = 40;

    /** Ký tự thuộc về một từ: chữ (kèm dấu tổ hợp của dạng NFD), chữ số, gạch dưới. */
    private static final String WORD_CHARS = "\\p{L}\\p{M}\\p{N}_";

    private static final String NOT_AFTER_WORD = "(?<![" + WORD_CHARS + "])";

    private static final String NOT_BEFORE_WORD = "(?![" + WORD_CHARS + "])";

    /**
     * 4 cặp dấu định dạng inline, mỗi cặp một nhóm bắt giữ nội dung bên trong.
     * Phải khớp luật với parser phía client ({@code inline_markdown_parser.dart})
     * để dòng xem trước và bong bóng tin nhắn không hiểu khác nhau.
     *
     * <p>`*`, `_`, `~` chỉ là dấu định dạng khi đứng ở ranh giới từ — phía ngoài
     * cặp dấu không được dính ký tự từ. Thiếu luật này thì tên biến, tên file
     * kiểu {@code NGO_VAN_PHIEN}, {@code APNS_KEY_ID} bị nuốt mất dấu.
     */
    private static final Pattern FORMAT_DELIMITERS = Pattern.compile(
            "`([^`\n]+)`"
            + "|" + NOT_AFTER_WORD + "\\*(?!\\s)([^*\n]*[^\\s*]|[^\\s*])\\*" + NOT_BEFORE_WORD
            + "|" + NOT_AFTER_WORD + "_(?!\\s)([^_\n]*[^\\s_]|[^\\s_])_" + NOT_BEFORE_WORD
            + "|" + NOT_AFTER_WORD + "~(?!\\s)([^~\n]*[^\\s~]|[^\\s~])~" + NOT_BEFORE_WORD);

    /**
     * Emoticon {@code :v} đứng riêng thành một từ (hai đầu là khoảng trắng hoặc
     * biên chuỗi) — cùng luật ranh giới với client ({@code chomp_emoticon.dart}).
     */
    private static final Pattern CHOMP_EMOTICON = Pattern.compile(
            "(?<!\\S):v(?!\\S)", Pattern.CASE_INSENSITIVE);

    /** Emoji Unicode gần giống nhất với biểu tượng {@code :v} app tự vẽ: mặt vàng há miệng, hai mắt mở. */
    private static final String CHOMP_EMOTICON_EMOJI = "😃";

    private MessagePreviewText() {}

    /**
     * Nội dung thông báo đẩy của một tin nhắn: như {@link #of}, nhưng {@code :v}
     * được đổi thành emoji Unicode.
     *
     * <p>Trong app, {@code :v} được vẽ thành biểu tượng riêng (Unicode không có
     * emoji tương đương). Thông báo của hệ điều hành chỉ hiện chữ thuần nên không
     * vẽ được biểu tượng đó. Snippet trích dẫn KHÔNG dùng hàm này — nó hiển thị
     * trong app, nơi {@code :v} vẫn được vẽ đúng.
     */
    public static String forNotification(String text, String contentType, String attachmentName) {
        return forNotification(text, contentType, attachmentName, false);
    }

    /**
     * Như {@link #forNotification(String, String, String)}. {@code hasFormat}: tin mang
     * định dạng của feature 040 — dấu {@code *}, {@code _}… trong chữ của nó là dấu
     * người gửi cố ý giữ, không phải cặp dấu định dạng, nên không được bóc.
     */
    public static String forNotification(String text, String contentType, String attachmentName,
                                         boolean hasFormat) {
        String preview = of(text, contentType, attachmentName, hasFormat);
        return CHOMP_EMOTICON.matcher(preview).replaceAll(CHOMP_EMOTICON_EMOJI);
    }

    /**
     * Mô tả ngắn của một tin nhắn. Với tin dạng {@code file}, nếu biết tên file gốc
     * thì hiển thị dạng {@code "[Tài liệu] tên_file"} (tên đã rút gọn) — vẫn giữ nhãn
     * loại để không bị nhầm thành tin nhắn text, nhưng kèm tên file cho có ngữ cảnh.
     * Chỉ áp dụng cho {@code file}: ảnh/video thường có tên tự sinh (IMG_xxxx) nên
     * chỉ cần nhãn.
     */
    public static String of(String text, String contentType, String attachmentName) {
        return of(text, contentType, attachmentName, false);
    }

    /**
     * Như {@link #of(String, String, String)}; {@code hasFormat} xem
     * {@link #forNotification(String, String, String, boolean)}.
     */
    public static String of(String text, String contentType, String attachmentName, boolean hasFormat) {
        if (text != null && !text.isBlank()) {
            return hasFormat ? text : stripInlineFormatting(text);
        }
        if (MessageContentType.FILE.equals(contentType)
                && attachmentName != null && !attachmentName.isBlank()) {
            return FILE_LABEL + " " + shortenFileName(attachmentName.trim());
        }
        return switch (contentType != null ? contentType : "") {
            case MessageContentType.IMAGE -> "[Hình ảnh]";
            case MessageContentType.VIDEO -> "[Video]";
            case MessageContentType.FILE -> FILE_LABEL;
            case MessageContentType.STICKER -> "[Sticker]";
            case MessageContentType.CONTACT -> "[Danh thiếp]";
            case MessageContentType.AUDIO -> "[Tin nhắn thoại]";
            case MessageContentType.LOCATION -> "[Vị trí]";
            case MessageContentType.POLL -> "[Bình chọn]";
            case MessageContentType.APPOINTMENT -> "[Lịch hẹn]";
            case MessageContentType.CALL -> "[Cuộc gọi]";
            default -> "[Phương tiện]";
        };
    }

    /**
     * Bóc dấu định dạng inline khỏi {@code text}, giữ nguyên nội dung:
     * {@code *_xin chào_*} → {@code xin chào}.
     *
     * <p>Lặp tới khi chuỗi không đổi để bóc được cả nhiều tầng lồng nhau; mỗi
     * lượt chuỗi ngắn đi nên vòng lặp luôn dừng.
     */
    public static String stripInlineFormatting(String text) {
        String result = text;
        while (true) {
            Matcher matcher = FORMAT_DELIMITERS.matcher(result);
            StringBuilder stripped = new StringBuilder();
            boolean matched = false;
            while (matcher.find()) {
                matched = true;
                matcher.appendReplacement(stripped, Matcher.quoteReplacement(innerContentOf(matcher)));
            }
            if (!matched) {
                return result;
            }
            matcher.appendTail(stripped);
            result = stripped.toString();
        }
    }

    /**
     * Chữ có ít nhất một cặp dấu định dạng inline hay không. Tin định dạng kiểu mới
     * (feature 040) cần biết điều này để quyết định có phải đánh dấu "giữ nguyên dấu
     * thô" hay không.
     */
    public static boolean containsInlineFormatting(String text) {
        return text != null && FORMAT_DELIMITERS.matcher(text).find();
    }

    /** Nội dung bên trong cặp dấu — đúng một trong 4 nhóm bắt khớp mỗi lần match. */
    private static String innerContentOf(Matcher matcher) {
        for (int group = 1; group <= 4; group++) {
            String inner = matcher.group(group);
            if (inner != null) {
                return inner;
            }
        }
        throw new IllegalStateException("FORMAT_DELIMITERS khớp nhưng không nhóm nào bắt được nội dung");
    }

    /**
     * Rút gọn tên file quá dài nhưng GIỮ phần đuôi mở rộng (vd {@code .pdf}) để
     * người dùng vẫn nhận ra loại file. Chèn {@code …} ở giữa. Tên ngắn giữ nguyên.
     */
    public static String shortenFileName(String name) {
        if (name.length() <= MAX_FILE_NAME_LENGTH) {
            return name;
        }
        int dot = name.lastIndexOf('.');
        String ext = (dot > 0 && name.length() - dot <= 8) ? name.substring(dot) : "";
        int keep = Math.max(1, MAX_FILE_NAME_LENGTH - ext.length() - 1);
        return name.substring(0, keep) + "…" + ext;
    }
}
