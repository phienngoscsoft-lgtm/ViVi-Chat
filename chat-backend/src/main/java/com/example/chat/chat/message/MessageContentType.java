package com.example.chat.chat.message;

/**
 * Constants cho cột `messages.content_type`. Dùng string thay vì enum Java
 * vì DB cũng string (VARCHAR(16)) — đồng bộ, dễ migrate (không cần ALTER
 * TYPE khi thêm kind mới). Mỗi feature mở rộng kind thêm 1 hằng vào đây.
 */
public final class MessageContentType {

    /** Tin nhắn văn bản thuần (mặc định, V1 init). */
    public static final String TEXT = "text";

    /** Feature 008 — Tin nhắn ảnh (image/jpeg, image/png, image/webp, image/gif). */
    public static final String IMAGE = "image";

    /** Feature 008 — Tin nhắn video (video/mp4, video/quicktime, video/webm). */
    public static final String VIDEO = "video";

    /** Feature 009 — File generic (pdf/docx/xlsx/zip/...). */
    public static final String FILE = "file";

    /** Feature 011 — Sticker preset từ pack hệ thống (PNG/WebP/GIF). */
    public static final String STICKER = "sticker";

    /** Feature 012 — Danh thiếp (contact card) chia sẻ snapshot info user khác. */
    public static final String CONTACT = "contact";

    /**
     * Feature 015 — Sự kiện hệ thống (system notice). Khác với TEXT do user gửi,
     * SYSTEM được backend tự sinh khi có biến cố lifecycle: "Nhóm đã được tạo",
     * "{X} đã thêm {Y}", "{X} đã rời nhóm",... FE render dạng pill centered xám
     * giữa khung chat, KHÔNG phải bubble cá nhân. `sender_id` chỉ là người gây
     * ra event (để JOIN displayName cho preview); UI không hiển thị avatar
     * sender với system message.
     */
    public static final String SYSTEM = "system";

    /** Feature 015 — Nhắc hẹn (Zalo-style appointment/reminder). */
    public static final String APPOINTMENT = "appointment";

    /** Feature — Tin nhắn thoại (voice message). */
    public static final String AUDIO = "audio";

    /** Feature — Vị trí (location share). Snapshot lat/lng + nhãn/địa chỉ tại send-time. */
    public static final String LOCATION = "location";

    /** Feature — Bình chọn (poll). Tham chiếu bảng polls qua metadata.poll_id. */
    public static final String POLL = "poll";

    /**
     * Feature 017 — Lịch sử cuộc gọi thoại/video. Backend tự sinh khi cuộc gọi
     * kết thúc (mọi outcome — FR-007); tham chiếu bảng calls qua metadata.call_id.
     * `text` là nhãn fallback tiếng Việt ("Cuộc gọi thoại · 4:32") cho preview.
     */
    public static final String CALL = "call";

    private MessageContentType() {}
}

