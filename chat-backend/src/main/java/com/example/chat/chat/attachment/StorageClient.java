package com.example.chat.chat.attachment;

/**
 * Boundary cho object storage (MinIO S3-compat trong dev; có thể swap S3 thật
 * ở production). Mock dễ trong unit test bằng cách inject interface này thay
 * vì depend trực tiếp `S3Client` của AWS SDK.
 */
public interface StorageClient {

    /**
     * Upload bytes lên storage và trả về URL public hoàn chỉnh.
     *
     * @param objectKey path tương đối trong bucket (vd `img/2026/05/uuid.jpg`).
     * @param bytes     nội dung file.
     * @param contentType mime đã verify qua magic-byte (KHÔNG dùng Content-Type
     *                    client gửi để chống lừa).
     * @return URL public đầy đủ để client tải về.
     */
    String upload(String objectKey, byte[] bytes, String contentType);

    /**
     * Upload theo luồng, không nạp cả tệp vào bộ nhớ — cho tệp lớn đã nằm trên đĩa
     * (multipart). Bên gọi chịu trách nhiệm đóng {@code content}.
     *
     * @param size số byte chính xác của {@code content}
     */
    void upload(String objectKey, java.io.InputStream content, long size, String contentType);

    /**
     * Sinh Pre-signed PUT URL để client upload trực tiếp lên storage.
     *
     * @param objectKey   path tương đối trong bucket.
     * @param contentType định dạng mime của file.
     * @return URL pre-signed dạng PUT.
     */
    String generatePresignedUrl(String objectKey, String contentType);

    /**
     * Xóa vật lý một object khỏi storage. Object đã không còn thì coi như xong.
     *
     * @param objectKey đường dẫn tương đối của object trong bucket.
     * @throws RuntimeException storage lỗi — bên gọi phải giữ nguyên trạng thái của mình
     *                          để lần sau thử lại, không được coi như đã xoá.
     */
    void delete(String objectKey);

    /**
     * Mở luồng đọc nội dung object (feature 045 — xuất dữ liệu người dùng). Bên gọi
     * phải đóng luồng.
     *
     * @throws RuntimeException object không còn hoặc storage lỗi
     */
    java.io.InputStream open(String objectKey);

    /**
     * Feature 016 — Sinh Pre-signed GET URL có thời hạn để client tải object.
     * Chữ ký là phép tính HMAC cục bộ, không round-trip sang storage.
     *
     * @param objectKey đường dẫn tương đối trong bucket.
     * @param ttl       thời hạn hiệu lực của URL.
     */
    String presignGet(String objectKey, java.time.Duration ttl);

    /**
     * Feature 016 — Lấy kích thước thật của object (HEAD request).
     *
     * @return empty nếu object không tồn tại.
     */
    java.util.OptionalLong headObjectSize(String objectKey);

    /**
     * Feature 016 — Đọc tối đa {@code maxBytes} byte đầu của object (range GET)
     * để detect magic-byte. Trả {@code null} nếu object không tồn tại.
     */
    byte[] readFirstBytes(String objectKey, int maxBytes);
}
