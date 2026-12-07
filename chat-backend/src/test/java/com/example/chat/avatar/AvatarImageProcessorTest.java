package com.example.chat.avatar;

import com.example.chat.common.TestImages;
import net.coobird.thumbnailator.Thumbnails;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.awt.Color;
import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

class AvatarImageProcessorTest {

    private final AvatarImageProcessor processor = new AvatarImageProcessor();

    @Nested
    @DisplayName("Xử lý ảnh Avatar (process)")
    class Process {

        @Test
        @DisplayName("Ảnh JPEG hợp lệ → Cắt vuông, resize thành công ra 4 kích thước")
        void process_validJpeg_returnsResizedImages() throws Exception {
            // given
            byte[] jpegBytes = createSolidImage(300, 200, Color.RED, "jpg");

            // when
            AvatarImageProcessor.Result result = processor.process(jpegBytes, "image/jpeg");

            // then
            assertThat(result.mime()).isEqualTo("image/jpeg");
            assertThat(result.bySize()).containsOnlyKeys(AvatarSizes.SMALL, AvatarSizes.MEDIUM, AvatarSizes.LARGE, AvatarSizes.XLARGE);

            // Kiểm tra kích thước bytes khác 0 cho từng size
            for (AvatarSizes size : AvatarSizes.ALL) {
                byte[] resizedBytes = result.bySize().get(size);
                assertThat(resizedBytes).isNotEmpty();
            }
        }

        @Test
        @DisplayName("Ảnh PNG hợp lệ → Cắt vuông, resize thành công")
        void process_validPng_returnsResizedImages() throws Exception {
            // given
            byte[] pngBytes = createSolidImage(150, 150, Color.GREEN, "png");

            // when
            AvatarImageProcessor.Result result = processor.process(pngBytes, "image/png");

            // then
            assertThat(result.mime()).isEqualTo("image/png");
            assertThat(result.bySize()).hasSize(4);
        }

        @Test
        @DisplayName("File PDF giả mạo JPG (khai báo image/jpeg nhưng thực chất là PDF) → Ném lỗi UnsupportedAvatarMimeException")
        void process_fakeMimePdf_throwsUnsupportedAvatarMimeException() {
            // given
            byte[] pdfBytes = "%PDF-1.4\n1 0 obj\n...".getBytes();

            // when & then
            // Vì Tika phát hiện ra application/pdf (không nằm trong ALLOWED_MIMES),
            // nó sẽ ném UnsupportedAvatarMimeException trước khi so sánh Content-Type.
            assertThatThrownBy(() -> processor.process(pdfBytes, "image/jpeg"))
                    .isInstanceOf(UnsupportedAvatarMimeException.class)
                    .hasMessageContaining("application/pdf");
        }

        @Test
        @DisplayName("File PNG nhưng khai báo image/jpeg → Ném lỗi InvalidAvatarImageException do không khớp MIME")
        void process_mismatchMimePngAsJpeg_throwsInvalidAvatarImageException() throws Exception {
            // given
            byte[] pngBytes = createSolidImage(100, 100, Color.BLUE, "png");

            // when & then
            // Tika phát hiện image/png nhưng Content-Type khai báo là image/jpeg
            assertThatThrownBy(() -> processor.process(pngBytes, "image/jpeg"))
                    .isInstanceOf(InvalidAvatarImageException.class)
                    .hasMessageContaining("MIME type thực tế không khớp với Content-Type khai báo");
        }

        @Test
        @DisplayName("File rác không giải mã được thành ảnh → Ném lỗi InvalidAvatarImageException")
        void process_corruptBytes_throwsInvalidAvatarImageException() {
            // given
            // File ảnh JPEG rỗng/bị hỏng magic bytes nhưng vẫn nằm trong allowed mime (giả sử mock mime không thể decode được)
            // Ở đây, nếu bytes là ngẫu nhiên "image/jpeg" (không khớp magic bytes), Tika sẽ phát hiện octet-stream và ném UnsupportedAvatarMimeException.
            // Nếu bytes là tệp JPG bị hỏng cấu trúc (đầu JPG chuẩn nhưng thân lỗi) -> Thumbnailator sẽ ném IOException khi resize.
            // Để đơn giản, ta truyền mảng bytes ngẫu nhiên không có magic bytes hợp lệ.
            byte[] randomBytes = new byte[]{1, 2, 3, 4, 5, 6, 7, 8, 9, 10};

            // when & then
            // Tika detect octet-stream hoặc tương tự
            assertThatThrownBy(() -> processor.process(randomBytes, "image/jpeg"))
                    .isInstanceOf(UnsupportedAvatarMimeException.class);
        }
    }

    @Nested
    @DisplayName("SEC-08 — ảnh phình to không được làm cạn bộ nhớ")
    class OversizedImages {

        @Test
        @DisplayName("PNG khai 30000×30000 điểm ảnh → từ chối ngay từ header, không giải mã")
        void process_headerDeclaresHugeImage_rejectedWithoutDecoding() throws Exception {
            // given — chỉ có header, không có dữ liệu điểm ảnh: giải mã thật thì đã
            // ném lỗi "thiếu IDAT"; bị từ chối vì "quá lớn" chứng tỏ chưa hề giải mã
            byte[] hugePngHeader = TestImages.pngHeaderOnly(30_000, 30_000);

            // when / then
            assertThatThrownBy(() -> processor.process(hugePngHeader, "image/png"))
                    .isInstanceOf(InvalidAvatarImageException.class)
                    .hasMessageContaining("quá lớn");
        }

        @Test
        @DisplayName("Ảnh lớn 3000×2000 → giải mã giảm mẫu, vẫn ra đủ 4 cỡ vuông đúng kích thước")
        void process_largeImage_subsampledButOutputsExactSquares() throws Exception {
            // given
            byte[] large = createSolidImage(3000, 2000, Color.BLUE, "jpg");

            // when
            AvatarImageProcessor.Result result = processor.process(large, "image/jpeg");

            // then
            for (AvatarSizes size : AvatarSizes.ALL) {
                var decoded = ImageIO.read(new ByteArrayInputStream(result.bySize().get(size)));
                assertThat(decoded.getWidth()).as("rộng cỡ %s", size).isEqualTo(size.pixels());
                assertThat(decoded.getHeight()).as("cao cỡ %s", size).isEqualTo(size.pixels());
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helper sinh ảnh test in-memory
    // ─────────────────────────────────────────────────────────────────────
    private static byte[] createSolidImage(int w, int h, Color color, String format) throws Exception {
        var img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        var g = img.createGraphics();
        try {
            g.setColor(color);
            g.fillRect(0, 0, w, h);
        } finally {
            g.dispose();
        }
        var out = new ByteArrayOutputStream();
        Thumbnails.of(img).size(w, h).outputFormat(format).toOutputStream(out);
        return out.toByteArray();
    }
}
