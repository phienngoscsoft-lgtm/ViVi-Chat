package com.example.chat.avatar;

import net.coobird.thumbnailator.Thumbnails;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class CoverImageProcessorTest {

    private final CoverImageProcessor processor = new CoverImageProcessor();

    @Nested
    @DisplayName("Cắt và xuất các cỡ ảnh bìa")
    class Resize {

        @Test
        @DisplayName("Ảnh ngang 3000×1200 → ra đủ 2 cỡ đúng tỉ lệ 3:1 (720×240, 1500×500)")
        void process_landscapeJpeg_returnsBothSizesAtThreeToOne() throws Exception {
            // given
            byte[] wideJpeg = encode(solidImage(3000, 1200, Color.BLUE, BufferedImage.TYPE_INT_RGB), "jpg");

            // when
            Map<CoverSizes, byte[]> result = processor.process(wideJpeg, "image/jpeg");

            // then
            assertThat(result).containsOnlyKeys(CoverSizes.REGULAR, CoverSizes.LARGE);
            assertDimensions(result.get(CoverSizes.REGULAR), 720, 240);
            assertDimensions(result.get(CoverSizes.LARGE), 1500, 500);
        }

        @Test
        @DisplayName("Ảnh dọc 1000×2000 → vẫn cắt giữa về đúng khung 3:1")
        void process_portraitImage_isCenterCroppedToThreeToOne() throws Exception {
            byte[] tallJpeg = encode(solidImage(1000, 2000, Color.RED, BufferedImage.TYPE_INT_RGB), "jpg");

            Map<CoverSizes, byte[]> result = processor.process(tallJpeg, "image/jpeg");

            assertDimensions(result.get(CoverSizes.LARGE), 1500, 500);
        }
    }

    @Nested
    @DisplayName("Định dạng đầu ra")
    class OutputFormat {

        @Test
        @DisplayName("PNG trong suốt (client Flutter chỉ xuất được PNG) → lưu thành JPEG, phần trong suốt thành nền trắng")
        void process_transparentPng_isEncodedAsJpegOnWhite() throws Exception {
            // given — ảnh PNG trong suốt hoàn toàn
            byte[] transparentPng = encode(
                    solidImage(1500, 500, new Color(0, 0, 0, 0), BufferedImage.TYPE_INT_ARGB), "png");

            // when
            byte[] large = processor.process(transparentPng, "image/png").get(CoverSizes.LARGE);

            // then
            assertThat(large).as("đầu ra phải là JPEG (magic bytes FF D8)")
                    .startsWith((byte) 0xFF, (byte) 0xD8);
            int centerPixel = ImageIO.read(new ByteArrayInputStream(large)).getRGB(750, 250);
            assertThat(new Color(centerPixel).getRed())
                    .as("điểm ảnh trong suốt phải thành trắng, không phải đen")
                    .isGreaterThan(240);
        }
    }

    @Nested
    @DisplayName("Từ chối file không phải ảnh hợp lệ — cùng luật với avatar")
    class Rejection {

        @Test
        @DisplayName("PDF khai báo image/jpeg → UnsupportedAvatarMimeException")
        void process_pdfDisguisedAsJpeg_throwsUnsupportedMime() {
            byte[] pdf = "%PDF-1.4 fake content".getBytes();

            assertThatThrownBy(() -> processor.process(pdf, "image/jpeg"))
                    .isInstanceOf(UnsupportedAvatarMimeException.class);
        }

        @Test
        @DisplayName("PNG thật nhưng khai báo image/jpeg → InvalidAvatarImageException")
        void process_pngDeclaredAsJpeg_throwsInvalidImage() throws Exception {
            byte[] png = encode(solidImage(300, 100, Color.GREEN, BufferedImage.TYPE_INT_RGB), "png");

            assertThatThrownBy(() -> processor.process(png, "image/jpeg"))
                    .isInstanceOf(InvalidAvatarImageException.class);
        }
    }

    // ─────────────────────────────────────────────────────────────────────

    private static void assertDimensions(byte[] jpeg, int expectedWidth, int expectedHeight) throws IOException {
        BufferedImage decoded = ImageIO.read(new ByteArrayInputStream(jpeg));
        assertThat(decoded.getWidth()).as("chiều rộng").isEqualTo(expectedWidth);
        assertThat(decoded.getHeight()).as("chiều cao").isEqualTo(expectedHeight);
    }

    private static byte[] encode(BufferedImage image, String format) throws IOException {
        var out = new ByteArrayOutputStream();
        Thumbnails.of(image).scale(1).outputFormat(format).toOutputStream(out);
        return out.toByteArray();
    }

    private static BufferedImage solidImage(int width, int height, Color color, int imageType) {
        var image = new BufferedImage(width, height, imageType);
        var graphics = image.createGraphics();
        try {
            graphics.setComposite(java.awt.AlphaComposite.Src);
            graphics.setColor(color);
            graphics.fillRect(0, 0, width, height);
        } finally {
            graphics.dispose();
        }
        return image;
    }
}
