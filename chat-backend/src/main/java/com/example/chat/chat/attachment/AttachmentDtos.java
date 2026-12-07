package com.example.chat.chat.attachment;

/**
 * DTO cho endpoint upload attachment (Feature 008; mở rộng Feature 016).
 */
public class AttachmentDtos {

    /**
     * Response sau khi upload thành công. Client giữ `id` để gửi trong
     * `SendMessageRequest.attachment.attachmentId` khi đính vào tin nhắn, và
     * để refresh link tải khi hết hạn.
     *
     * @param id           định danh attachment (bản ghi DB, feature 016).
     * @param url          presigned GET URL ngắn hạn để render/tải.
     * @param urlExpiresAt epoch millis thời điểm `url` hết hạn; client gọi
     *                     GET /api/attachments/{id}/url để lấy link mới.
     * @param mime         mime đã verify magic-byte (multipart) hoặc khai báo
     *                     (presign — verify lại lúc gắn vào tin nhắn).
     * @param size         dung lượng theo byte.
     * @param name         tên file gốc do user pick (đã sanitize).
     * @param width        chiều rộng pixel (chỉ image).
     * @param height       chiều cao pixel (chỉ image).
     * @param durationMs   thời lượng ms (chỉ video/audio; null khi chưa extract).
     */
    public record UploadResponse(
            String id,
            String url,
            Long urlExpiresAt,
            String mime,
            long size,
            String name,
            Integer width,
            Integer height,
            Long durationMs) {}

    public record PresignRequest(
            String name,
            String mime,
            long size,
            Integer width,
            Integer height,
            Long durationMs) {}

    public record PresignedUrlResponse(
            String uploadUrl,
            UploadResponse attachment) {}

    /** Feature 016 — Response refresh link tải (FR-004/FR-016). */
    public record RefreshUrlResponse(String url, long expiresAt) {}

    private AttachmentDtos() {}
}
