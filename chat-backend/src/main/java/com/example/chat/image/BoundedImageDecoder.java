package com.example.chat.image;

import net.coobird.thumbnailator.util.exif.ExifFilterUtils;
import net.coobird.thumbnailator.util.exif.ExifUtils;
import net.coobird.thumbnailator.util.exif.Orientation;

import javax.imageio.ImageIO;
import javax.imageio.ImageReadParam;
import javax.imageio.ImageReader;
import javax.imageio.stream.ImageInputStream;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.util.Iterator;

/**
 * Giải mã ảnh người dùng tải lên với bộ nhớ có trần — luật chống "bom ảnh" dùng chung
 * cho avatar (feature 015) và sticker cá nhân (feature 039).
 *
 * <p>Vì sao không để Thumbnailator / ImageIO tự đọc: chúng giải mã ảnh gốc đủ kích
 * thước. Một PNG 746KB khai 16000×16000 bung ra 768MB heap (đo thật) — một người tải
 * ảnh là đủ làm backend hết bộ nhớ (SEC-08). Ở đây kích thước đọc từ header trước;
 * vượt trần thì từ chối khi chưa giải mã gì, còn lại giải mã có giảm mẫu
 * (subsampling) xuống vừa đủ cho cỡ cần tạo.
 *
 * <p>Một nguồn duy nhất cho luật này: hai bản sao của một luật bảo mật sẽ trôi khác
 * nhau theo thời gian. Lớp thuần, không trạng thái, không I/O ngoài đọc bytes đã có.
 */
public final class BoundedImageDecoder {

    private BoundedImageDecoder() {}

    /** Kích thước khai trong header, chưa áp hướng xoay EXIF. */
    public record ImageDimensions(int width, int height) {
        public long pixels() {
            return (long) width * height;
        }

        public int longEdge() {
            return Math.max(width, height);
        }

        public int shortEdge() {
            return Math.min(width, height);
        }
    }

    /**
     * Đọc kích thước ảnh từ header, KHÔNG giải mã điểm ảnh nào.
     *
     * @throws InvalidImageException {@link InvalidImageException.Reason#UNREADABLE}
     *                               nếu không có bộ đọc nào nhận nội dung này
     */
    public static ImageDimensions readDimensions(byte[] bytes) {
        try (ImageInputStream in = ImageIO.createImageInputStream(new ByteArrayInputStream(bytes))) {
            ImageReader reader = firstReader(in);
            try {
                reader.setInput(in, true, false);
                return new ImageDimensions(reader.getWidth(0), reader.getHeight(0));
            } finally {
                reader.dispose();
            }
        } catch (IOException e) {
            throw InvalidImageException.unreadable(e);
        }
    }

    /**
     * Giải mã ảnh, từ chối ảnh khai vượt {@code maxSourcePixels} trước khi giải mã.
     *
     * @param minDecodedShortEdge cạnh ngắn tối thiểu sau giảm mẫu — đặt gấp đôi cỡ lớn
     *                            nhất cần tạo để ảnh thu nhỏ từ đó vẫn nét
     * @return ảnh đã áp hướng xoay EXIF (ảnh chụp dọc từ điện thoại đứng đúng chiều)
     * @throws InvalidImageException {@code TOO_MANY_PIXELS} hoặc {@code UNREADABLE}
     */
    public static BufferedImage decode(byte[] bytes, long maxSourcePixels, int minDecodedShortEdge) {
        try (ImageInputStream in = ImageIO.createImageInputStream(new ByteArrayInputStream(bytes))) {
            ImageReader reader = firstReader(in);
            try {
                reader.setInput(in, true, false);
                var dimensions = new ImageDimensions(reader.getWidth(0), reader.getHeight(0));
                if (dimensions.pixels() > maxSourcePixels) {
                    throw InvalidImageException.tooManyPixels(dimensions);
                }
                ImageReadParam param = reader.getDefaultReadParam();
                int step = Math.max(1, dimensions.shortEdge() / minDecodedShortEdge);
                param.setSourceSubsampling(step, step, 0, 0);
                BufferedImage decoded = reader.read(0, param);
                return applyExifOrientation(decoded, reader);
            } finally {
                reader.dispose();
            }
        } catch (IOException e) {
            throw InvalidImageException.unreadable(e);
        }
    }

    private static ImageReader firstReader(ImageInputStream in) {
        if (in == null) {
            throw InvalidImageException.unreadable(null);
        }
        Iterator<ImageReader> readers = ImageIO.getImageReaders(in);
        if (!readers.hasNext()) {
            throw InvalidImageException.unreadable(null);
        }
        return readers.next();
    }

    private static BufferedImage applyExifOrientation(BufferedImage image, ImageReader reader) {
        Orientation orientation;
        try {
            orientation = ExifUtils.getExifOrientation(reader, 0);
        } catch (IOException | RuntimeException e) {
            return image; // không có / hỏng EXIF — giữ nguyên như ảnh đọc ra
        }
        if (orientation == null || orientation == Orientation.TOP_LEFT) {
            return image;
        }
        return ExifFilterUtils.getFilterForOrientation(orientation).apply(image);
    }
}
