package com.example.chat.chat.sticker.personal;

import com.example.chat.common.ApiException;
import com.example.chat.image.BoundedImageDecoder;
import com.example.chat.image.InvalidImageException;
import net.coobird.thumbnailator.Thumbnails;
import org.apache.tika.Tika;
import org.springframework.stereotype.Component;

import javax.imageio.IIOImage;
import javax.imageio.ImageIO;
import javax.imageio.ImageWriteParam;
import javax.imageio.ImageWriter;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Set;

/**
 * Feature 039 — Biến ảnh người dùng tải lên thành ảnh sticker chuẩn (research R3).
 *
 * <p>Không tin ứng dụng: kể cả khi ứng dụng đã gửi đúng chuẩn, máy chủ vẫn kiểm định
 * dạng theo nội dung, chặn kích thước từ header trước khi giải mã (FR-014/015), rồi mã
 * hoá lại. Mã hoá lại còn xoá metadata EXIF (toạ độ GPS của ảnh chụp) và làm bytes ổn
 * định — cùng ảnh nguồn luôn ra cùng hash, nhờ đó chống trùng và chống tạo lặp.
 *
 * <p>Đầu ra chỉ PNG/JPEG: thư viện WebP của backend (TwelveMonkeys) chỉ đọc được, không
 * ghi được. PNG khi có điểm ảnh trong suốt (sticker tách nền), JPEG khi không — ảnh chụp
 * thường nhỏ hơn 5–10 lần.
 */
@Component
public class StickerImageProcessor {

    private static final Set<String> ACCEPTED_MIMES = Set.of("image/jpeg", "image/png", "image/webp");

    /** Giải mã tới cạnh ngắn gấp đôi cạnh xuất để ảnh thu nhỏ từ đó vẫn nét — như avatar. */
    private static final int DECODE_OVERSAMPLING = 2;

    /** Mỗi lượt vượt trần dung lượng thì thu cạnh dài còn 85% rồi mã hoá lại. */
    private static final double SHRINK_STEP = 0.85;

    /** Dưới cỡ này sticker không còn đọc được; tới đây vẫn vượt trần là ảnh bất thường. */
    private static final int MIN_OUTPUT_EDGE = 128;

    private static final float JPEG_QUALITY = 0.9f;

    /**
     * Ứng dụng cắt khung đúng ≤ 4:1 rồi thu về 512px; làm tròn cạnh ngắn có thể đẩy tỉ lệ
     * nhích quá 4 một chút (vd 512×127). Dung sai này để không từ chối ảnh hợp lệ.
     */
    private static final double ASPECT_RATIO_TOLERANCE = 1.02;

    private static final int OPAQUE_ALPHA = 0xFF;

    private final PersonalStickerProperties props;
    private final Tika tika = new Tika();

    public StickerImageProcessor(PersonalStickerProperties props) {
        this.props = props;
    }

    /**
     * @throws ApiException 400 STICKER_UNSUPPORTED_FORMAT | STICKER_IMAGE_TOO_LARGE |
     *                      STICKER_BAD_ASPECT_RATIO | STICKER_INVALID_IMAGE
     */
    public ProcessedStickerImage process(byte[] uploaded) {
        requireAcceptedFormat(uploaded);
        requireAcceptableDimensions(uploaded);
        BufferedImage source = decode(uploaded);
        boolean transparent = hasTransparentPixel(source);
        return encodeWithinByteBudget(source, transparent);
    }

    private void requireAcceptedFormat(byte[] uploaded) {
        String detected = tika.detect(uploaded);
        if (!ACCEPTED_MIMES.contains(detected)) {
            throw ApiException.badRequest("STICKER_UNSUPPORTED_FORMAT",
                    "Chỉ nhận ảnh JPG, PNG hoặc WebP");
        }
    }

    /** Chặn trên header — CHƯA giải mã điểm ảnh nào (chống bom ảnh, FR-015). */
    private void requireAcceptableDimensions(byte[] uploaded) {
        BoundedImageDecoder.ImageDimensions dimensions;
        try {
            dimensions = BoundedImageDecoder.readDimensions(uploaded);
        } catch (InvalidImageException e) {
            throw invalidImage();
        }
        if (dimensions.longEdge() > props.maxInputEdge()) {
            throw ApiException.badRequest("STICKER_IMAGE_TOO_LARGE",
                    "Ảnh quá lớn, mỗi cạnh tối đa " + props.maxInputEdge() + " điểm ảnh");
        }
        double aspectRatio = (double) dimensions.longEdge() / Math.max(1, dimensions.shortEdge());
        if (aspectRatio > props.maxAspectRatio() * ASPECT_RATIO_TOLERANCE) {
            throw ApiException.badRequest("STICKER_BAD_ASPECT_RATIO",
                    "Ảnh quá dài hoặc quá dẹt để làm sticker");
        }
    }

    private BufferedImage decode(byte[] uploaded) {
        long maxSourcePixels = (long) props.maxInputEdge() * props.maxInputEdge();
        int minDecodedShortEdge = props.outputMaxEdge() * DECODE_OVERSAMPLING;
        try {
            return BoundedImageDecoder.decode(uploaded, maxSourcePixels, minDecodedShortEdge);
        } catch (InvalidImageException e) {
            throw invalidImage();
        }
    }

    /** Có ít nhất một điểm ảnh không đục hoàn toàn — cần PNG để giữ nền trong suốt. */
    static boolean hasTransparentPixel(BufferedImage image) {
        if (!image.getColorModel().hasAlpha()) {
            return false;
        }
        int[] row = new int[image.getWidth()];
        for (int y = 0; y < image.getHeight(); y++) {
            image.getRGB(0, y, image.getWidth(), 1, row, 0, image.getWidth());
            for (int argb : row) {
                if ((argb >>> 24) < OPAQUE_ALPHA) {
                    return true;
                }
            }
        }
        return false;
    }

    /**
     * Thu về cạnh dài ≤ output-max-edge rồi mã hoá; vượt output-max-bytes (ảnh nhiều chi
     * tiết có nền trong suốt) thì tự giảm cạnh tới khi vừa thay vì từ chối (FR-010).
     */
    private ProcessedStickerImage encodeWithinByteBudget(BufferedImage source, boolean transparent) {
        int maxEdge = props.outputMaxEdge();
        while (maxEdge >= MIN_OUTPUT_EDGE) {
            BufferedImage fitted = fitWithin(source, maxEdge);
            byte[] encoded = transparent ? encodePng(fitted) : encodeJpeg(fitted);
            if (encoded.length <= props.outputMaxBytes()) {
                String mime = transparent ? ProcessedStickerImage.MIME_PNG : ProcessedStickerImage.MIME_JPEG;
                return new ProcessedStickerImage(encoded, mime,
                        fitted.getWidth(), fitted.getHeight(), sha256Hex(encoded));
            }
            maxEdge = (int) Math.floor(maxEdge * SHRINK_STEP);
        }
        throw invalidImage();
    }

    /** Giữ tỉ lệ, cạnh dài ≤ {@code maxEdge}; ảnh nhỏ hơn giữ nguyên — phóng to chỉ làm mờ. */
    private static BufferedImage fitWithin(BufferedImage source, int maxEdge) {
        int longEdge = Math.max(source.getWidth(), source.getHeight());
        if (longEdge <= maxEdge) {
            return source;
        }
        try {
            return Thumbnails.of(source).size(maxEdge, maxEdge).asBufferedImage();
        } catch (IOException e) {
            throw invalidImage();
        }
    }

    private static byte[] encodePng(BufferedImage image) {
        try (var out = new ByteArrayOutputStream()) {
            ImageIO.write(image, "png", out);
            return out.toByteArray();
        } catch (IOException e) {
            throw invalidImage();
        }
    }

    /**
     * JPEG không có kênh alpha: ghi thẳng ảnh ARGB ra JPEG thì màu bị lệch (ảnh ửng
     * hồng) hoặc bộ ghi từ chối, nên chép sang ảnh RGB trước.
     */
    private static byte[] encodeJpeg(BufferedImage image) {
        var rgb = new BufferedImage(image.getWidth(), image.getHeight(), BufferedImage.TYPE_INT_RGB);
        var graphics = rgb.createGraphics();
        try {
            graphics.drawImage(image, 0, 0, null);
        } finally {
            graphics.dispose();
        }
        ImageWriter writer = ImageIO.getImageWritersByFormatName("jpeg").next();
        try (var out = new ByteArrayOutputStream();
             var imageOut = ImageIO.createImageOutputStream(out)) {
            ImageWriteParam param = writer.getDefaultWriteParam();
            param.setCompressionMode(ImageWriteParam.MODE_EXPLICIT);
            param.setCompressionQuality(JPEG_QUALITY);
            writer.setOutput(imageOut);
            writer.write(null, new IIOImage(rgb, null, null), param);
            imageOut.flush();
            return out.toByteArray();
        } catch (IOException e) {
            throw invalidImage();
        } finally {
            writer.dispose();
        }
    }

    private static String sha256Hex(byte[] bytes) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes));
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("JVM thiếu SHA-256", e);
        }
    }

    private static ApiException invalidImage() {
        return ApiException.badRequest("STICKER_INVALID_IMAGE", "Không đọc được ảnh này");
    }
}
