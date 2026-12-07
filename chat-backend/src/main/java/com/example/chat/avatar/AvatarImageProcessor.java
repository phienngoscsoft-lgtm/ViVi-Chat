package com.example.chat.avatar;

import net.coobird.thumbnailator.Thumbnails;
import net.coobird.thumbnailator.geometry.Positions;
import org.springframework.stereotype.Component;

import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.EnumMap;
import java.util.Map;

/**
 * Feature 015 — Validate + center-crop + resize avatar ra 4 size render-ready.
 *
 * <p>Trách nhiệm:
 * <ol>
 *   <li>Detect mime thực sự qua magic bytes (Tika) — không tin Content-Type
 *       của client (defense in depth).</li>
 *   <li>Reject nếu mime không thuộc {JPEG, PNG, WebP}.</li>
 *   <li>Reject nếu file không decode được như ảnh.</li>
 *   <li>Center-crop về tỉ lệ vuông 1:1, resize ra 4 size (64/128/256/512 px),
 *       giữ format gốc (jpg → jpg, png → png, webp → webp).</li>
 * </ol>
 *
 * <p>Size cap 5 MB được validate ở caller ({@code AvatarService}) — class này
 * chỉ xử lý nội dung. Luật nhận ảnh (MIME, chống bom ảnh) nằm ở
 * {@link ProfileImageSource}, dùng chung với ảnh bìa.
 */
@Component
public class AvatarImageProcessor {

    /** Cạnh ngắn tối thiểu sau giảm mẫu — gấp đôi cỡ lớn nhất cần tạo để ảnh thu nhỏ vẫn nét. */
    private static final int DECODE_MIN_EDGE = AvatarSizes.XLARGE.pixels() * 2;

    /**
     * @param bytes nội dung file gốc
     * @return {@link Result} chứa mime đã detect + map size → bytes đã resize
     */
    public Result process(byte[] bytes) {
        return process(bytes, null);
    }

    /**
     * @param bytes nội dung file gốc
     * @param declaredContentType Content-Type do client khai báo
     * @return {@link Result} chứa mime đã detect + map size → bytes đã resize
     */
    public Result process(byte[] bytes, String declaredContentType) {
        String detectedMime = ProfileImageSource.validatedMime(bytes, declaredContentType);
        String thumbFormat = formatNameOf(detectedMime);

        // Giải mã MỘT lần thành ảnh vuông cỡ lớn nhất, các cỡ nhỏ thu từ ảnh đó.
        // Trước đây mỗi cỡ giải mã lại ảnh gốc đủ kích thước — 4 lần (SEC-08).
        BufferedImage largest = cropToLargestSquare(
                ProfileImageSource.decodeBounded(bytes, DECODE_MIN_EDGE));
        Map<AvatarSizes, byte[]> resized = new EnumMap<>(AvatarSizes.class);
        for (var size : AvatarSizes.ALL) {
            resized.put(size, resizeOne(largest, size, thumbFormat));
        }
        return new Result(detectedMime, resized);
    }

    private static BufferedImage cropToLargestSquare(BufferedImage source) {
        int edge = AvatarSizes.XLARGE.pixels();
        try {
            return Thumbnails.of(source)
                    .crop(Positions.CENTER)
                    .size(edge, edge)
                    .asBufferedImage();
        } catch (IOException e) {
            throw new InvalidAvatarImageException("Không xử lý được ảnh", e);
        }
    }

    private byte[] resizeOne(BufferedImage square, AvatarSizes size, String thumbFormat) {
        try (var out = new ByteArrayOutputStream()) {
            Thumbnails.of(square)
                    .size(size.pixels(), size.pixels())
                    .outputFormat(thumbFormat)
                    .toOutputStream(out);
            return out.toByteArray();
        } catch (IOException e) {
            throw new InvalidAvatarImageException("Không xử lý được ảnh ở size " + size.pixels(), e);
        }
    }

    /** Map mime → tên format cho Thumbnailator (jpg/png/webp). */
    private static String formatNameOf(String mime) {
        return switch (mime) {
            case "image/jpeg" -> "jpg";
            case "image/png"  -> "png";
            case "image/webp" -> "webp";
            default -> throw new UnsupportedAvatarMimeException(mime);
        };
    }

    public record Result(String mime, Map<AvatarSizes, byte[]> bySize) {}
}
