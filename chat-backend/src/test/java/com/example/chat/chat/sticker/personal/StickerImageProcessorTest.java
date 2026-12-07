package com.example.chat.chat.sticker.personal;

import com.example.chat.common.ApiException;
import com.example.chat.common.TestImages;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Base64;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DisplayName("StickerImageProcessor — chuẩn hoá ảnh sticker cá nhân")
class StickerImageProcessorTest {

    /** Toàn giá trị 0 → rơi về mặc định đã chốt: 4096 / 4:1 / 512px / 500KB. */
    private static final PersonalStickerProperties DEFAULTS =
            new PersonalStickerProperties(0, 0, null, 0, 0, 0, 0, 0, 0, null);

    /** WebP lossless 1×1 (ảnh thử chuẩn của Modernizr) — backend không tự ghi được WebP. */
    private static final byte[] ONE_PIXEL_WEBP =
            Base64.getDecoder().decode("UklGRhoAAABXRUJQVlA4TA0AAAAvAAAAEAcQERGIiP4HAA==");

    private final StickerImageProcessor processor = new StickerImageProcessor(DEFAULTS);

    @Nested
    @DisplayName("Định dạng đầu ra")
    class OutputFormat {

        @Test
        @DisplayName("PNG có nền trong suốt → PNG, nền vẫn trong suốt")
        void shouldKeepTransparency_whenPngHasTransparentPixels() throws IOException {
            // FR-009: sticker tách nền giữ được nền trong suốt
            var result = processor.process(TestImages.transparentPng(400, 400));

            assertThat(result.mime()).isEqualTo("image/png");
            assertThat(result.fileExtension()).isEqualTo("png");
            BufferedImage decoded = read(result.bytes());
            assertThat(decoded.getRGB(0, 0) >>> 24).as("góc ảnh phải trong suốt").isZero();
            assertThat(decoded.getRGB(200, 200) >>> 24).as("giữa ảnh phải đục").isEqualTo(0xFF);
        }

        @Test
        @DisplayName("JPEG ảnh chụp (không trong suốt) → JPEG")
        void shouldEncodeJpeg_whenImageIsOpaque() {
            // FR-009: không trong suốt thì dùng định dạng nén nhỏ hơn
            var result = processor.process(TestImages.solid(800, 600, Color.ORANGE, "jpg"));

            assertThat(result.mime()).isEqualTo("image/jpeg");
            assertThat(result.fileExtension()).isEqualTo("jpg");
        }

        @Test
        @DisplayName("PNG đục hoàn toàn → JPEG (không phí dung lượng cho kênh alpha thừa)")
        void shouldEncodeJpeg_whenPngHasNoTransparentPixel() {
            var result = processor.process(TestImages.solid(300, 300, Color.GREEN, "png"));

            assertThat(result.mime()).isEqualTo("image/jpeg");
        }

        @Test
        @DisplayName("WebP đầu vào → đọc được, xuất PNG/JPEG")
        void shouldAcceptWebpInput_andReencode() {
            var result = processor.process(ONE_PIXEL_WEBP);

            assertThat(result.mime()).isIn("image/png", "image/jpeg");
            assertThat(result.width()).isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("Kích thước đầu ra")
    class OutputSize {

        @Test
        @DisplayName("2000×1000 → cạnh dài 512, giữ tỉ lệ 512×256")
        void shouldFitLongEdgeTo512_keepingAspectRatio() {
            // FR-008
            var result = processor.process(TestImages.solid(2000, 1000, Color.BLUE, "jpg"));

            assertThat(result.width()).isEqualTo(512);
            assertThat(result.height()).isEqualTo(256);
        }

        @Test
        @DisplayName("Ảnh nhỏ 300×200 → giữ nguyên, không phóng to")
        void shouldNotUpscale_whenImageIsSmallerThanOutputEdge() {
            // Edge case: phóng to chỉ làm mờ mà không thêm chi tiết
            var result = processor.process(TestImages.solid(300, 200, Color.BLUE, "jpg"));

            assertThat(result.width()).isEqualTo(300);
            assertThat(result.height()).isEqualTo(200);
        }

        @Test
        @DisplayName("JPEG chụp dọc (EXIF xoay 90°) → sticker đứng đúng chiều, metadata EXIF bị xoá")
        void shouldApplyExifOrientation_andStripMetadata() {
            // Edge case ảnh chụp dọc; mã hoá lại xoá EXIF (có thể chứa toạ độ GPS)
            var result = processor.process(TestImages.jpegWithExifOrientation(40, 20, 6));

            assertThat(result.width()).isEqualTo(20);
            assertThat(result.height()).isEqualTo(40);
            assertThat(new String(result.bytes(), StandardCharsets.ISO_8859_1)).doesNotContain("Exif");
        }

        @Test
        @DisplayName("PNG nhiễu nhiều chi tiết vượt 500KB ở 512px → tự thu nhỏ tới khi ≤ 500KB")
        void shouldShrinkUntilWithinByteBudget_whenEncodedPngTooHeavy() {
            // FR-010: vượt trần dung lượng thì tự giảm kích thước, không từ chối người dùng
            byte[] noisy = TestImages.noisyTransparentPng(512, 512, 42);
            assertThat(noisy.length).as("tiền đề: ảnh nhiễu phải nặng hơn trần").isGreaterThan(512_000);

            var result = processor.process(noisy);

            assertThat(result.bytes().length).isLessThanOrEqualTo(512_000);
            assertThat(result.width()).isLessThan(512);
        }
    }

    @Nested
    @DisplayName("Từ chối ảnh không hợp lệ")
    class Rejections {

        @Test
        @DisplayName("PNG khai 5000×5000 → 400 STICKER_IMAGE_TOO_LARGE, chặn từ header")
        void shouldRejectFromHeader_whenEdgeExceedsLimit() {
            // FR-015: header-only — giải mã thật sẽ ném lỗi thiếu dữ liệu chứ không phải "quá lớn"
            assertThatThrownBy(() -> processor.process(TestImages.pngHeaderOnly(5000, 5000)))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("STICKER_IMAGE_TOO_LARGE");
        }

        @Test
        @DisplayName("Ảnh 1000×200 (5:1) → 400 STICKER_BAD_ASPECT_RATIO")
        void shouldReject_whenAspectRatioExceedsFourToOne() {
            assertThatThrownBy(() -> processor.process(TestImages.solid(1000, 200, Color.RED, "png")))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("STICKER_BAD_ASPECT_RATIO");
        }

        @Test
        @DisplayName("Ảnh 800×200 (đúng 4:1) → hợp lệ")
        void shouldAccept_whenAspectRatioIsExactlyFourToOne() {
            var result = processor.process(TestImages.solid(800, 200, Color.RED, "jpg"));

            assertThat(result.width()).isEqualTo(512);
            assertThat(result.height()).isEqualTo(128);
        }

        @Test
        @DisplayName("PDF đổi đuôi → 400 STICKER_UNSUPPORTED_FORMAT (dò theo nội dung)")
        void shouldReject_whenContentIsNotAnImage() {
            // FR-014: không tin tên/đuôi file
            byte[] pdf = "%PDF-1.4\n1 0 obj << >> endobj\n".getBytes(StandardCharsets.US_ASCII);

            assertThatThrownBy(() -> processor.process(pdf))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("STICKER_UNSUPPORTED_FORMAT");
        }

        @Test
        @DisplayName("PNG chỉ có header (không có điểm ảnh) → 400 STICKER_INVALID_IMAGE")
        void shouldReject_whenImageCannotBeDecoded() {
            assertThatThrownBy(() -> processor.process(TestImages.pngHeaderOnly(100, 100)))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("STICKER_INVALID_IMAGE");
        }
    }

    @Test
    @DisplayName("Cùng ảnh nguồn xử lý hai lần → cùng bytes, cùng hash (nền của chống trùng / tạo lặp)")
    void shouldProduceSameHash_whenSameInputProcessedTwice() {
        // FR-013, FR-037
        byte[] photo = TestImages.solid(1200, 900, Color.MAGENTA, "jpg");

        var first = processor.process(photo);
        var second = processor.process(photo);

        assertThat(first.sha256Hex()).hasSize(64).isEqualTo(second.sha256Hex());
        assertThat(first.bytes()).isEqualTo(second.bytes());
    }

    private static BufferedImage read(byte[] bytes) throws IOException {
        return ImageIO.read(new ByteArrayInputStream(bytes));
    }
}
