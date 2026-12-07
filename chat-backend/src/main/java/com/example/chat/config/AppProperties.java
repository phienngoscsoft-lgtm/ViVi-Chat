package com.example.chat.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.List;

@ConfigurationProperties(prefix = "app")
public record AppProperties(Jwt jwt, Cors cors, MessageActions messageActions, Typing typing, Storage storage, ReadReceipts readReceipts, Room room, Attachment attachment, Gif gif, MyDocuments myDocuments) {

    @org.springframework.boot.context.properties.bind.ConstructorBinding
    public AppProperties(Jwt jwt, Cors cors, MessageActions messageActions, Typing typing, Storage storage, ReadReceipts readReceipts, Room room, Attachment attachment, Gif gif, MyDocuments myDocuments) {
        this.jwt = jwt;
        this.cors = cors;
        this.messageActions = messageActions;
        this.typing = typing;
        this.storage = storage;
        this.readReceipts = readReceipts;
        this.room = room;
        this.attachment = attachment == null ? defaultAttachment() : attachment;
        this.gif = gif == null ? defaultGif() : gif;
        this.myDocuments = myDocuments == null ? defaultMyDocuments() : myDocuments;
    }

    public AppProperties(Jwt jwt, Cors cors, MessageActions messageActions, Typing typing, Storage storage, ReadReceipts readReceipts, Room room, Attachment attachment, Gif gif) {
        this(jwt, cors, messageActions, typing, storage, readReceipts, room, attachment, gif, defaultMyDocuments());
    }

    public AppProperties(Jwt jwt, Cors cors, MessageActions messageActions, Typing typing, Storage storage, ReadReceipts readReceipts, Room room, Attachment attachment) {
        this(jwt, cors, messageActions, typing, storage, readReceipts, room, attachment, defaultGif());
    }

    public AppProperties(Jwt jwt, Cors cors, MessageActions messageActions, Typing typing, Storage storage, ReadReceipts readReceipts, Room room) {
        this(jwt, cors, messageActions, typing, storage, readReceipts, room, defaultAttachment());
    }

    public AppProperties(Jwt jwt, Cors cors, MessageActions messageActions, Typing typing, Storage storage, ReadReceipts readReceipts) {
        this(jwt, cors, messageActions, typing, storage, readReceipts, defaultRoom(), defaultAttachment());
    }

    public static MessageActions defaultMessageActions() {
        return new MessageActions(
                new MessageActions.Bookmark(1000),
                new MessageActions.Forward(20, 10),
                new MessageActions.Hide(50),
                new MessageActions.Recall(50, 24));
    }

    public static Typing defaultTyping() {
        return new Typing(2, 3);
    }

    public static Room defaultRoom() {
        return new Room(3, 100, 50, 100);
    }

    public static Attachment defaultAttachment() {
        return new Attachment(24, "0 30 2 * * *");
    }

    public static Gif defaultGif() {
        return new Gif(null, null, null, null, 0);
    }

    public static MyDocuments defaultMyDocuments() {
        return new MyDocuments(0, 0, 0, null);
    }

    public record Jwt(String secret, int ttlMinutes, int refreshTokenTtlDays, int maxDevices) {}

    public record Room(int minMembers, int maxMembers, int defaultHistoryLimit, int maxHistoryLimit) {}

    public record ReadReceipts(int maxGroupMembers) {}

    public record Cors(List<String> allowedOrigins) {}

    public record MessageActions(Bookmark bookmark, Forward forward, Hide hide, Recall recall) {
        public record Bookmark(int maxPerUser) {}
        public record Forward(int maxMessagesPerBatch, int maxRecipientsPerBatch) {}
        public record Hide(int maxPerBatch) {}
        public record Recall(int maxPerBatch, int recallWindowHours) {}
    }

    /**
     * Feature 004 — Typing Indicator. Cấu hình debounce + timeout cho cả backend
     * (rate-limit publish) và frontend (timeout ẩn indicator).
     */
    public record Typing(int debounceSeconds, int clientTimeoutSeconds) {}

    /**
     * Feature 008 — Attachment storage (MinIO S3-compatible). `publicBaseUrl`
     * là prefix URL mà client tải về (mặc định MinIO local: http://localhost:9000/{bucket}).
     * Chấp nhận mọi định dạng file — mime thật do server detect qua magic-byte
     * (Tika) chỉ để ghi metadata + phân loại size limit, không dùng để từ chối.
     */
    public record Storage(
            String endpoint,
            String region,
            String bucket,
            String accessKey,
            String secretKey,
            String publicBaseUrl,
            int maxImageMb,
            int maxVideoMb,
            int maxFileMb,
            int maxAudioMb,
            int downloadUrlTtlMinutes,
            int probeTimeoutSeconds) {

        /**
         * Feature 016 — TTL presigned GET; thiếu config → mặc định 15 phút.
         * {@code probeTimeoutSeconds}: trần cho mỗi lệnh nhỏ tới storage (HEAD, đọc vài
         * KB đầu, xoá) — chúng chạy TRONG transaction giữ connection DB; thiếu config → 5s.
         */
        public Storage {
            if (downloadUrlTtlMinutes <= 0) {
                downloadUrlTtlMinutes = 15;
            }
            if (probeTimeoutSeconds <= 0) {
                probeTimeoutSeconds = 5;
            }
        }
    }

    /**
     * Feature 016 — Vòng đời attachment. `orphanHours` là hạn file mồ côi
     * (PENDING chưa gắn vào tin nhắn) trước khi {@code AttachmentGcJob} dọn;
     * `gcCron` là chu kỳ chạy job (đặt sau MessageGcJob 2:00 để tránh chồng).
     */
    /**
     * Tab GIF — kho GIF ngoài (KLIPY). Thiếu {@code apiKey} thì tính năng tự tắt
     * và client ẩn tab, thay vì lỗi lúc chạy.
     *
     * <p>{@code maxSendBytes} là trần cho bản GIF tải về gửi đi: bản "hd" của
     * KLIPY có thể tới vài MB, quá nặng cho một tin nhắn chat thông thường.
     */
    public record Gif(String apiKey, String baseUrl, String locale, String contentFilter, long maxSendBytes) {
        public Gif {
            if (baseUrl == null || baseUrl.isBlank()) {
                baseUrl = "https://api.klipy.com";
            }
            if (locale == null || locale.isBlank()) {
                locale = "vi_VN";
            }
            if (contentFilter == null || contentFilter.isBlank()) {
                contentFilter = "medium";
            }
            if (maxSendBytes <= 0) {
                maxSendBytes = 5L * 1024 * 1024;
            }
        }
    }

    public record Attachment(int orphanHours, String gcCron) {
        public Attachment {
            if (orphanHours <= 0) {
                orphanHours = 24;
            }
            if (gcCron == null || gcCron.isBlank()) {
                gcCron = "0 30 2 * * *";
            }
        }
    }

    /**
     * Feature 031 — Hạn mức kho cá nhân "My Documents".
     *
     * <p>{@code quotaMb} là trần dung lượng mỗi người dùng; vượt trần thì nội
     * dung lưu mới mang diện TEMPORARY và tự xoá sau {@code temporaryTtlDays}
     * — đường lưu không bao giờ bị từ chối vì hết chỗ (FR-010).
     *
     * <p>Đơn vị MB ở cấu hình cho người vận hành đọc được ngay; API trả byte để
     * client tính phần trăm không phải đoán đơn vị.
     */
    public record MyDocuments(int quotaMb, int warnPercent, int temporaryTtlDays, String expiryCron) {
        public MyDocuments {
            if (quotaMb <= 0) {
                quotaMb = 100;
            }
            if (warnPercent <= 0 || warnPercent > 100) {
                warnPercent = 80;
            }
            if (temporaryTtlDays <= 0) {
                temporaryTtlDays = 30;
            }
            if (expiryCron == null || expiryCron.isBlank()) {
                expiryCron = "0 0 3 * * *";
            }
        }

        public long quotaBytes() {
            return quotaMb * 1024L * 1024L;
        }
    }
}
