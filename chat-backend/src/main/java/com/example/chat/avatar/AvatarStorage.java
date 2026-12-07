package com.example.chat.avatar;

/**
 * Feature 015 — Boundary giữa AvatarService và backend lưu trữ object.
 *
 * <p>Service chỉ biết "put bytes ở key, delete key"; không biết MinIO vs S3 thật.
 * Khi cần chuyển sang AWS S3 production, chỉ cần thêm impl khác — không sửa
 * service.
 */
public interface AvatarStorage {

    /**
     * Upload object lên bucket avatar.
     *
     * @param objectKey   path key (vd "user/abc/128.jpg") — KHÔNG kèm bucket
     * @param bytes       payload binary
     * @param contentType MIME (vd "image/jpeg")
     */
    void put(String objectKey, byte[] bytes, String contentType);

    /**
     * Xoá object. Idempotent — không throw nếu key không tồn tại.
     */
    void delete(String objectKey);
}
