package com.example.chat.avatar;

import com.example.chat.image.BoundedImageDecoder;
import com.example.chat.image.InvalidImageException;
import org.apache.tika.Tika;

import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.util.Set;

/**
 * Kiểm tra và giải mã ảnh gốc người dùng tải lên làm ảnh hồ sơ (avatar, ảnh bìa).
 *
 * <p>Hai loại ảnh khác nhau ở cách cắt và các cỡ đầu ra, nhưng phải chung đúng một
 * luật nhận ảnh — nếu không, một lỗ hổng vá ở avatar (giả MIME, bom ảnh) sẽ vẫn mở
 * ở ảnh bìa.
 */
final class ProfileImageSource {

    static final Set<String> ALLOWED_MIMES = Set.of("image/jpeg", "image/png", "image/webp");

    /**
     * Trần số điểm ảnh của ảnh gốc. Ảnh chụp điện thoại hiện nay tối đa khoảng 50MP (chế
     * độ 200MP là ngoại lệ hiếm) — vượt 100MP gần như chắc chắn là ảnh cố tình phình.
     * Nhờ giải mã có giảm mẫu, trần này chủ yếu chặn thời gian CPU chứ không phải bộ nhớ.
     */
    static final long MAX_SOURCE_PIXELS = 100_000_000L;

    private static final Tika TIKA = new Tika();

    private ProfileImageSource() {}

    /**
     * MIME thật của ảnh (đọc magic bytes, không tin client).
     *
     * @throws UnsupportedAvatarMimeException ảnh không phải JPEG/PNG/WebP
     * @throws InvalidAvatarImageException    client khai một định dạng ảnh nhưng nội dung là định dạng khác
     */
    static String validatedMime(byte[] bytes, String declaredContentType) {
        String detectedMime = detectMime(bytes);
        if (!ALLOWED_MIMES.contains(detectedMime)) {
            throw new UnsupportedAvatarMimeException(detectedMime);
        }
        String declaredMime = normalizeDeclared(declaredContentType);
        if (ALLOWED_MIMES.contains(declaredMime) && !declaredMime.equals(detectedMime)) {
            throw new InvalidAvatarImageException("MIME type thực tế không khớp với Content-Type khai báo");
        }
        return detectedMime;
    }

    /** Detect MIME bằng magic bytes của Tika. */
    private static String detectMime(byte[] bytes) {
        try (var in = new ByteArrayInputStream(bytes)) {
            return TIKA.detect(in);
        } catch (IOException e) {
            // ByteArrayInputStream không bao giờ throw — defensive.
            throw new InvalidAvatarImageException("Không đọc được nội dung file", e);
        }
    }

    /**
     * Giải mã ảnh với bộ nhớ có trần qua {@link BoundedImageDecoder} (luật chống bom ảnh
     * SEC-08 dùng chung với sticker cá nhân), đổi lỗi sang mã lỗi của ảnh hồ sơ để hành
     * vi HTTP giữ nguyên.
     *
     * @param minDecodedShortEdge cạnh ngắn tối thiểu sau giảm mẫu — đủ lớn để cỡ đầu ra
     *                            lớn nhất vẫn nét
     */
    static BufferedImage decodeBounded(byte[] bytes, int minDecodedShortEdge) {
        try {
            return BoundedImageDecoder.decode(bytes, MAX_SOURCE_PIXELS, minDecodedShortEdge);
        } catch (InvalidImageException e) {
            throw new InvalidAvatarImageException(e.getMessage(), e);
        }
    }

    /** "image/jpg" là cách gọi sai phổ biến của JPEG — coi như "image/jpeg". */
    private static String normalizeDeclared(String declaredContentType) {
        if (declaredContentType == null) {
            return "";
        }
        String normalized = declaredContentType.trim().toLowerCase();
        return "image/jpg".equals(normalized) ? "image/jpeg" : normalized;
    }
}
