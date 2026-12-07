package com.example.chat.chat.attachment;

import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.config.AppProperties;
import org.apache.tika.Tika;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import javax.imageio.ImageIO;
import javax.imageio.ImageReader;
import javax.imageio.stream.ImageInputStream;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.time.Instant;
import java.time.LocalDate;

/**
 * Service upload + cấp quyền tải attachment (Feature 008; siết bảo mật ở
 * Feature 016).
 *
 * <p>Chấp nhận MỌI định dạng file — không còn allowlist mime. Tika detect
 * magic-byte (kèm tên file làm hint phân biệt loại con trong cùng container,
 * vd xlsx/docx đều là zip) chỉ để GHI NHẬN mime thật + phân loại size limit,
 * không dùng để từ chối.
 *
 * <p>Upload multipart: đọc bytes → Tika detect → check size → upload MinIO →
 * ghi row {@code attachments} (PENDING, verified=true).
 *
 * <p>Presign: validate size KHAI BÁO → ghi row PENDING (verified=false)
 * → trả presigned PUT. Mime/size thật được ghi nhận tại
 * {@link #verifyAndAttach} khi gắn vào tin nhắn.
 *
 * <p>Mọi URL tải trả về client là presigned GET ngắn hạn ({@link AttachmentUrlSigner});
 * bucket đã tắt anonymous download.
 */
@Service
public class AttachmentService {

    private static final Logger log = LoggerFactory.getLogger(AttachmentService.class);

    /** Số byte đầu đọc từ storage để Tika detect magic-byte khi verify presign. */
    private static final int MAGIC_BYTE_PROBE_BYTES = 16 * 1024;

    private final StorageClient storage;
    private final AppProperties.Storage cfg;
    private final AttachmentRepository attachmentRepo;
    private final AttachmentUrlSigner urlSigner;
    private final RoomHistoryVisibility historyVisibility;
    private final Tika tika = new Tika();

    public AttachmentService(StorageClient storage, AppProperties props,
                             AttachmentRepository attachmentRepo,
                             AttachmentUrlSigner urlSigner,
                             RoomHistoryVisibility historyVisibility) {
        this.storage = storage;
        this.cfg = props.storage();
        this.attachmentRepo = attachmentRepo;
        this.urlSigner = urlSigner;
        this.historyVisibility = historyVisibility;
    }

    public AttachmentDtos.PresignedUrlResponse getPresignedUrl(
            AttachmentDtos.PresignRequest req, String uploaderId) {
        final String mime = req.mime();
        if (mime == null || mime.isBlank()) {
            throw ApiException.badRequest("INVALID_MIME", "Mime type không được để trống");
        }

        final Kind kind = detectKind(mime);
        if (req.size() <= 0) {
            throw ApiException.badRequest("EMPTY_FILE", "File rỗng");
        }
        ensureWithinSizeLimit(req.size(), kind);

        final String id = newAttachmentId();
        final String objectKey = buildObjectKey(kind, mime, id, req.name());

        // Row PENDING với metadata KHAI BÁO — verify nội dung thật lúc attach.
        var entity = new AttachmentEntity(id, uploaderId, objectKey, mime, req.size(),
                sanitizeName(req.name()), req.width(), req.height(), req.durationMs(),
                false, Instant.now());
        attachmentRepo.save(entity);

        final String uploadUrl = storage.generatePresignedUrl(objectKey, mime);
        return new AttachmentDtos.PresignedUrlResponse(uploadUrl, toUploadResponse(entity));
    }

    /**
     * Upload multipart kiểu cũ (app trước feature 016). Tệp multipart đã nằm ở tệp tạm
     * trên đĩa nên đọc theo luồng: trước đây {@code getBytes()} nạp cả tệp (tới 200MB)
     * vào heap, SDK chép thêm một bản nữa — vài request song song là backend hết bộ nhớ
     * (SEC-08).
     */
    public AttachmentDtos.UploadResponse upload(MultipartFile file, String uploaderId) {
        final long size = file.getSize();
        if (size == 0) {
            throw ApiException.badRequest("EMPTY_FILE", "File rỗng");
        }
        final String filename = file.getOriginalFilename();
        try {
            final String mime = detectMime(readHead(file), filename);
            final Kind kind = detectKind(mime);
            ensureWithinSizeLimit(size, kind);

            final String id = newAttachmentId();
            final String objectKey = buildObjectKey(kind, mime, id, filename);
            try (InputStream content = file.getInputStream()) {
                storage.upload(objectKey, content, size, mime);
            }
            ImageSize imageSize = kind == Kind.IMAGE ? readImageSize(file.getInputStream()) : ImageSize.UNKNOWN;
            return saveVerified(id, uploaderId, objectKey, mime, size, filename, imageSize);
        } catch (IOException e) {
            throw ApiException.badRequest("READ_FAILED", "Không đọc được file");
        }
    }

    private static byte[] readHead(MultipartFile file) throws IOException {
        try (InputStream in = file.getInputStream()) {
            return in.readNBytes(MAGIC_BYTE_PROBE_BYTES);
        }
    }

    /**
     * Upload nội dung đã nằm sẵn trong bộ nhớ của server (vd GIF backend tải về
     * từ kho ngoài) theo đúng đường của multipart: Tika detect magic-byte →
     * check size → đẩy lên storage → ghi row đã kiểm chứng.
     */
    public AttachmentDtos.UploadResponse uploadBytes(byte[] bytes, String filename, String uploaderId) {
        if (bytes.length == 0) {
            throw ApiException.badRequest("EMPTY_FILE", "File rỗng");
        }

        final String mime = detectMime(bytes, filename);
        final Kind kind = detectKind(mime);
        ensureWithinSizeLimit(bytes.length, kind);

        final String id = newAttachmentId();
        final String objectKey = buildObjectKey(kind, mime, id, filename);
        storage.upload(objectKey, bytes, mime);

        ImageSize imageSize = kind == Kind.IMAGE
                ? readImageSize(new ByteArrayInputStream(bytes))
                : ImageSize.UNKNOWN;
        return saveVerified(id, uploaderId, objectKey, mime, bytes.length, filename, imageSize);
    }

    /** Nội dung đã Tika-verify tại chỗ → verified=true, attach không cần re-check. */
    private AttachmentDtos.UploadResponse saveVerified(String id, String uploaderId, String objectKey,
                                                       String mime, long size, String filename,
                                                       ImageSize imageSize) {
        var entity = new AttachmentEntity(id, uploaderId, objectKey, mime, size,
                sanitizeName(filename), imageSize.width(), imageSize.height(), null,
                true, Instant.now());
        attachmentRepo.save(entity);
        return toUploadResponse(entity);
    }

    /**
     * Đọc kích thước từ header ảnh, KHÔNG giải mã điểm ảnh. Trước đây dùng
     * {@code ImageIO.read} — giải mã cả ảnh chỉ để lấy hai con số: một PNG vài trăm KB
     * khai 16000×16000 điểm ảnh bung ra gần 1GB heap (SEC-08).
     */
    private static ImageSize readImageSize(InputStream content) {
        try (content; ImageInputStream in = ImageIO.createImageInputStream(content)) {
            var readers = in == null ? null : ImageIO.getImageReaders(in);
            if (readers == null || !readers.hasNext()) {
                return ImageSize.UNKNOWN;
            }
            ImageReader reader = readers.next();
            try {
                reader.setInput(in, true, true);
                return new ImageSize(reader.getWidth(0), reader.getHeight(0));
            } finally {
                reader.dispose();
            }
        } catch (IOException | RuntimeException e) {
            return ImageSize.UNKNOWN; // không đọc được kích thước — trả null như trước
        }
    }

    private record ImageSize(Integer width, Integer height) {
        static final ImageSize UNKNOWN = new ImageSize(null, null);
    }

    /**
     * Feature 016 (FR-007/FR-008) — Gắn attachment vào tin nhắn. Gọi từ
     * {@code MessageService.persist} trong cùng transaction lưu message.
     *
     * <p>Với attachment chưa kiểm chứng (upload qua presign): HEAD lấy size
     * thật + Tika detect magic-byte trên {@value MAGIC_BYTE_PROBE_BYTES} byte
     * đầu. Sai lệch → xoá object, đánh dấu DELETED, ném lỗi 400. Hợp lệ →
     * ghi đè mime/size thật, verified=true.
     *
     * <p><b>Cân nhắc scale (feature 016):</b> hai lệnh gọi MinIO ở đây (HEAD +
     * range GET 16KB) chạy TRONG transaction gửi tin, giữ connection DB trong
     * lúc I/O mạng. Ở prod MinIO co-located (cùng docker network) mỗi lượt chỉ
     * vài ms nên không đáng kể tới ~vài nghìn lượt gửi file đồng thời — vượt xa
     * mốc 300 user (đã có pool 30 lo headroom). KHI nào cần scale tới hàng nghìn
     * lượt/giây thì tách phần verify này ra ngoài transaction (verify trước, chỉ
     * markAttached trong tx). Không tối ưu sớm ở quy mô hiện tại — nhưng mỗi lệnh
     * dò có trần {@code app.storage.probe-timeout-seconds}, để MinIO treo không giữ
     * connection tới ~2 phút như trước (rà soát DB 2026-09-26).
     *
     * <p>Dòng attachment bị khoá tới hết transaction gửi tin: {@code AttachmentGcJob}
     * kiểm lại "còn mồ côi" dưới cùng khoá đó, nên không xoá được tệp vừa gắn vào tin.
     *
     * @return entity ở trạng thái ATTACHED với metadata đã kiểm chứng.
     */
    @Transactional
    public AttachmentEntity verifyAndAttach(String attachmentId, String senderId) {
        var attachment = attachmentRepo.findForUpdateByIdAndUploaderId(attachmentId, senderId)
                .orElseThrow(() -> ApiException.badRequest("ATTACHMENT_NOT_FOUND",
                        "Attachment không tồn tại hoặc không thuộc về bạn"));
        if (attachment.getStatus() == AttachmentEntity.Status.DELETED) {
            throw ApiException.badRequest("ATTACHMENT_EXPIRED",
                    "File đã hết hạn, vui lòng gửi lại");
        }

        if (!attachment.isVerified()) {
            verifyPresignedContent(attachment);
        }

        if (attachment.getStatus() == AttachmentEntity.Status.PENDING) {
            attachment.setStatus(AttachmentEntity.Status.ATTACHED);
            attachment.setAttachedAt(Instant.now());
        }
        return attachmentRepo.save(attachment);
    }

    /**
     * Feature 016 (FR-002..FR-006, FR-014) — Cấp link tải mới cho attachment.
     * Điều kiện: người gọi là thành viên hiện tại của conversation chứa ít
     * nhất một tin nhắn sống tham chiếu attachment, và tin đó nằm trong phần
     * lịch sử người gọi được xem (Feature 029 FR-018).
     */
    public AttachmentDtos.RefreshUrlResponse refreshUrl(String attachmentId, String userId) {
        var attachment = attachmentRepo.findById(attachmentId)
                .filter(a -> a.getStatus() != AttachmentEntity.Status.DELETED)
                .orElseThrow(() -> ApiException.notFound("Attachment không tồn tại"));
        if (!canViewSomeLiveReference(attachmentId, userId)) {
            // FR-015 — log giám sát: KHÔNG log URL đã ký, chỉ định danh.
            log.warn("Từ chối cấp link tải attachment: userId={}, attachmentId={}",
                    userId, attachmentId);
            throw ApiException.forbidden("FORBIDDEN", "Bạn không có quyền tải file này");
        }
        var signed = urlSigner.sign(attachment.getObjectKey());
        return new AttachmentDtos.RefreshUrlResponse(
                signed.url(), signed.expiresAt().toEpochMilli());
    }

    /**
     * Một tệp có thể nằm ở nhiều hội thoại (chuyển tiếp dùng chung attachment),
     * nên chỉ cần MỘT tin tham chiếu mà người gọi được thấy. Mốc hiển thị tính
     * theo từng hội thoại bằng chính luật của hàng tin — không chép luật vào SQL.
     */
    private boolean canViewSomeLiveReference(String attachmentId, String userId) {
        for (String conversationId
                : attachmentRepo.findConversationIdsWithLiveReference(attachmentId, userId)) {
            Instant visibleFrom = historyVisibility.visibleFrom(userId, conversationId);
            if (visibleFrom == null || attachmentRepo.existsLiveReferenceCreatedAfter(
                    attachmentId, userId, conversationId, visibleFrom)) {
                return true;
            }
        }
        return false;
    }

    /**
     * Kiểm chứng nội dung thật trên storage cho attachment upload qua presign.
     * Không từ chối theo định dạng — mime detect được (magic-byte + tên file)
     * chỉ dùng để ghi đè metadata khai báo và chọn size limit theo loại.
     */
    private void verifyPresignedContent(AttachmentEntity attachment) {
        var actualSize = storage.headObjectSize(attachment.getObjectKey());
        if (actualSize.isEmpty()) {
            markDeleted(attachment);
            throw ApiException.badRequest("ATTACHMENT_EXPIRED",
                    "File đã hết hạn, vui lòng gửi lại");
        }

        byte[] head = storage.readFirstBytes(attachment.getObjectKey(), MAGIC_BYTE_PROBE_BYTES);
        if (head == null || head.length == 0) {
            deleteObjectAndMark(attachment);
            throw ApiException.badRequest("EMPTY_FILE", "File rỗng");
        }
        final String actualMime = normalizeAudioContainer(
                detectMime(head, attachment.getName()), attachment);

        final Kind kind = detectKind(actualMime);
        final int maxMb = maxMbFor(kind);
        if (actualSize.getAsLong() > maxMb * 1024L * 1024L) {
            deleteObjectAndMark(attachment);
            throw ApiException.badRequest("FILE_TOO_LARGE",
                    "File quá lớn (>" + maxMb + "MB)");
        }

        // Ghi đè metadata khai báo bằng giá trị thật đã kiểm chứng.
        attachment.setMime(actualMime);
        attachment.setSizeBytes(actualSize.getAsLong());
        attachment.setVerified(true);
    }

    private void deleteObjectAndMark(AttachmentEntity attachment) {
        try {
            storage.delete(attachment.getObjectKey());
        } catch (RuntimeException e) {
            // Người gửi phải nhận đúng lỗi nghiệp vụ (tệp rỗng / quá lớn) chứ không phải
            // 500. Lỗi nghiệp vụ đó rollback transaction nên tệp vẫn PENDING, và
            // AttachmentGcJob sẽ xoá object sau.
            log.warn("Không xoá được object tệp bị từ chối, để job dọn tệp thử lại: attachmentId={}: {}",
                    attachment.getId(), e.getMessage());
        }
        markDeleted(attachment);
    }

    private void markDeleted(AttachmentEntity attachment) {
        attachment.setStatus(AttachmentEntity.Status.DELETED);
        attachmentRepo.save(attachment);
    }

    private AttachmentDtos.UploadResponse toUploadResponse(AttachmentEntity entity) {
        var signed = urlSigner.sign(entity.getObjectKey());
        return new AttachmentDtos.UploadResponse(
                entity.getId(),
                signed.url(),
                signed.expiresAt().toEpochMilli(),
                entity.getMime(),
                entity.getSizeBytes(),
                entity.getName(),
                entity.getWidth(),
                entity.getHeight(),
                entity.getDurationMs());
    }

    private static String newAttachmentId() {
        return "att_" + UlidCreator.nextUlid();
    }

    private String buildObjectKey(Kind kind, String mime, String id, String originalName) {
        final String prefix = switch (kind) {
            case IMAGE -> "img";
            case VIDEO -> "video";
            case AUDIO -> "audio";
            case FILE -> "file";
        };
        String extension = guessExtension(mime);
        if (extension.isEmpty()) {
            extension = extensionFrom(originalName);
        }
        final LocalDate now = LocalDate.now();
        return String.format("%s/%d/%02d/%s%s",
                prefix, now.getYear(), now.getMonthValue(), id, extension);
    }

    private void ensureWithinSizeLimit(long sizeBytes, Kind kind) {
        final int maxMb = maxMbFor(kind);
        if (sizeBytes > maxMb * 1024L * 1024L) {
            throw ApiException.badRequest(
                    "FILE_TOO_LARGE",
                    "File quá lớn (>" + maxMb + "MB)");
        }
    }

    private int maxMbFor(Kind kind) {
        return switch (kind) {
            case IMAGE -> cfg.maxImageMb();
            case VIDEO -> cfg.maxVideoMb();
            case AUDIO -> cfg.maxAudioMb();
            case FILE -> cfg.maxFileMb();
        };
    }

    private String guessExtension(String mime) {
        return switch (mime) {
            case "image/jpeg" -> ".jpg";
            case "image/png" -> ".png";
            case "image/webp" -> ".webp";
            case "image/gif" -> ".gif";
            case "video/mp4" -> ".mp4";
            case "video/quicktime" -> ".mov";
            case "video/webm" -> ".webm";
            case "application/pdf" -> ".pdf";
            case "application/msword" -> ".doc";
            case "application/vnd.openxmlformats-officedocument.wordprocessingml.document" -> ".docx";
            case "application/vnd.ms-excel" -> ".xls";
            case "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" -> ".xlsx";
            case "application/vnd.ms-powerpoint" -> ".ppt";
            case "application/vnd.openxmlformats-officedocument.presentationml.presentation" -> ".pptx";
            case "application/zip" -> ".zip";
            case "application/x-rar-compressed" -> ".rar";
            case "application/x-7z-compressed" -> ".7z";
            case "application/x-tar" -> ".tar";
            case "application/gzip" -> ".gz";
            case "text/plain" -> ".txt";
            case "text/csv" -> ".csv";
            case "audio/mpeg" -> ".mp3";
            case "audio/wav" -> ".wav";
            case "audio/webm" -> ".webm";
            case "audio/aac" -> ".aac";
            case "audio/m4a", "audio/mp4", "audio/x-m4a" -> ".m4a";
            case "audio/ogg" -> ".ogg";
            case "application/json" -> ".json";
            default -> "";
        };
    }

    /**
     * Đuôi file lấy từ tên gốc — fallback cho mime ngoài bảng
     * {@link #guessExtension}. Chỉ nhận chữ/số ≤ 10 ký tự để objectKey sạch.
     */
    private static String extensionFrom(String originalName) {
        if (originalName == null) return "";
        int dotIndex = originalName.lastIndexOf('.');
        if (dotIndex < 0 || dotIndex == originalName.length() - 1) return "";
        String extension = originalName.substring(dotIndex + 1).toLowerCase();
        return extension.matches("[a-z0-9]{1,10}") ? "." + extension : "";
    }

    /**
     * Detect mime bằng magic-byte, kèm tên file làm hint. Tika chỉ nhìn bytes
     * KHÔNG phân biệt được loại con trong cùng container (xlsx/docx/pptx đều là
     * zip → "application/x-tika-ooxml"; doc/xls/ppt cũ đều là OLE2) — tên file
     * giúp chọn đúng loại con. Magic-byte vẫn thắng khi hai nguồn mâu thuẫn
     * (file HTML đội lốt .png vẫn ra text/html).
     */
    private String detectMime(byte[] bytes, String filename) {
        return (filename == null || filename.isBlank())
                ? tika.detect(bytes)
                : tika.detect(bytes, filename);
    }

    /**
     * Chuẩn hoá mime cho tin nhắn thoại. Tika chỉ nhìn magic-byte nên KHÔNG phân
     * biệt được audio-only MP4 (voice .m4a) với video MP4 — file thoại .m4a của
     * Android bị detect thành {@code video/mp4}, còn của iOS thành {@code audio/mp4}
     * / {@code audio/x-m4a}. Khi container là họ MP4 mà client khai audio hoặc có
     * {@code durationMs} (tín hiệu voice message), coi là {@code audio/mp4} để phân
     * loại nhất quán thành AUDIO trên mọi nền tảng. Mime khác giữ nguyên.
     *
     * <p>Client đã khai {@code video/*} thì giữ là video: {@code durationMs} lúc đó
     * là độ dài video (vd video chia sẻ từ hệ thống), không phải tín hiệu tin thoại.
     * Coi nhầm thành AUDIO thì video bị áp hạn mức thoại (vài MB) → không gửi được.
     */
    private String normalizeAudioContainer(String detected, AttachmentEntity attachment) {
        final boolean isMp4Family = "video/mp4".equals(detected)
                || "audio/mp4".equals(detected)
                || "audio/x-m4a".equals(detected)
                || "application/mp4".equals(detected);
        if (!isMp4Family) {
            return detected;
        }
        final String declaredMime = attachment.getMime();
        if (declaredMime != null && declaredMime.startsWith("video/")) {
            return detected;
        }
        final boolean declaredAudio = declaredMime != null && declaredMime.startsWith("audio/");
        final boolean hasDuration = attachment.getDurationMs() != null;
        return (declaredAudio || hasDuration) ? "audio/mp4" : detected;
    }

    /**
     * Phân loại mime → {@link Kind} để chọn size limit + objectKey prefix.
     * Chỉ chia 4 nhóm; mở rộng kind mới thì thêm 1 nhánh.
     */
    private Kind detectKind(String mime) {
        if (mime.startsWith("image/")) return Kind.IMAGE;
        if (mime.startsWith("video/")) return Kind.VIDEO;
        if (mime.startsWith("audio/")) return Kind.AUDIO;
        return Kind.FILE;
    }

    private enum Kind { IMAGE, VIDEO, AUDIO, FILE }

    private String sanitizeName(String raw) {
        if (raw == null || raw.isBlank()) return "file";
        // Cắt path traversal + ký tự shell, giới hạn 100 ký tự.
        String cleaned = raw.replaceAll("[/\\\\\\x00<>:\"|?*]", "_");
        return cleaned.length() > 100 ? cleaned.substring(0, 100) : cleaned;
    }
}
