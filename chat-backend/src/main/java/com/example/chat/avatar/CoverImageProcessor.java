package com.example.chat.avatar;

import net.coobird.thumbnailator.Thumbnails;
import net.coobird.thumbnailator.geometry.Positions;
import org.springframework.stereotype.Component;

import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.EnumMap;
import java.util.Map;

/**
 * Cắt ảnh bìa về tỉ lệ 3:1 (giữa ảnh) và xuất các cỡ {@link CoverSizes}.
 *
 * <p>Khác avatar: đầu ra luôn là JPEG. Ảnh bìa là ảnh chụp khổ lớn — giữ PNG (client
 * Flutter chỉ xuất được PNG khi tự cắt) thì mỗi ảnh nặng gấp 5–10 lần mà không cần
 * nền trong suốt. Phần trong suốt (nếu có) được phủ nền trắng trước khi mã hoá.
 */
@Component
public class CoverImageProcessor {

    public static final String OUTPUT_MIME = "image/jpeg";

    private static final String OUTPUT_FORMAT = "jpg";
    private static final double JPEG_QUALITY = 0.85;

    /** Đủ để cỡ lớn nhất vẫn nét kể cả khi ảnh gốc là ảnh dọc (bị cắt theo chiều rộng). */
    private static final int DECODE_MIN_EDGE = CoverSizes.LARGE.width();

    /**
     * @param bytes               nội dung file gốc
     * @param declaredContentType Content-Type do client khai báo
     * @return map cỡ → bytes JPEG
     */
    public Map<CoverSizes, byte[]> process(byte[] bytes, String declaredContentType) {
        ProfileImageSource.validatedMime(bytes, declaredContentType);
        BufferedImage source = ProfileImageSource.decodeBounded(bytes, DECODE_MIN_EDGE);
        BufferedImage largest = flattenOnWhite(cropToLargest(source));

        Map<CoverSizes, byte[]> resized = new EnumMap<>(CoverSizes.class);
        for (var size : CoverSizes.ALL) {
            resized.put(size, encodeJpeg(largest, size));
        }
        return resized;
    }

    private static BufferedImage cropToLargest(BufferedImage source) {
        try {
            return Thumbnails.of(source)
                    .crop(Positions.CENTER)
                    .size(CoverSizes.LARGE.width(), CoverSizes.LARGE.height())
                    .asBufferedImage();
        } catch (IOException e) {
            throw new InvalidAvatarImageException("Không xử lý được ảnh", e);
        }
    }

    /** JPEG không có kênh alpha — ghi thẳng ảnh ARGB sẽ ra màu sai. */
    private static BufferedImage flattenOnWhite(BufferedImage image) {
        var opaque = new BufferedImage(image.getWidth(), image.getHeight(), BufferedImage.TYPE_INT_RGB);
        var graphics = opaque.createGraphics();
        try {
            graphics.setColor(Color.WHITE);
            graphics.fillRect(0, 0, image.getWidth(), image.getHeight());
            graphics.drawImage(image, 0, 0, null);
        } finally {
            graphics.dispose();
        }
        return opaque;
    }

    private static byte[] encodeJpeg(BufferedImage image, CoverSizes size) {
        try (var out = new ByteArrayOutputStream()) {
            Thumbnails.of(image)
                    .size(size.width(), size.height())
                    .outputFormat(OUTPUT_FORMAT)
                    .outputQuality(JPEG_QUALITY)
                    .toOutputStream(out);
            return out.toByteArray();
        } catch (IOException e) {
            throw new InvalidAvatarImageException("Không xử lý được ảnh ở cỡ " + size.width(), e);
        }
    }
}
