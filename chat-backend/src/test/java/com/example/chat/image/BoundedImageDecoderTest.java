package com.example.chat.image;

import com.example.chat.common.TestImages;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

import java.awt.Color;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

@DisplayName("BoundedImageDecoder — giải mã ảnh với bộ nhớ có trần (SEC-08)")
class BoundedImageDecoderTest {

    private static final long ONE_HUNDRED_MEGAPIXELS = 100_000_000L;

    @Nested
    @DisplayName("readDimensions — chỉ đọc header")
    class ReadDimensions {

        @Test
        @DisplayName("PNG khai 30000×20000 → trả đúng kích thước mà không giải mã điểm ảnh nào")
        void shouldReturnDeclaredSize_whenOnlyHeaderPresent() {
            // header-only: giải mã thật sẽ ném lỗi thiếu dữ liệu
            byte[] headerOnly = TestImages.pngHeaderOnly(30_000, 20_000);

            var dimensions = BoundedImageDecoder.readDimensions(headerOnly);

            assertThat(dimensions.width()).isEqualTo(30_000);
            assertThat(dimensions.height()).isEqualTo(20_000);
            assertThat(dimensions.longEdge()).isEqualTo(30_000);
            assertThat(dimensions.shortEdge()).isEqualTo(20_000);
        }

        @Test
        @DisplayName("Bytes không phải ảnh → InvalidImageException UNREADABLE")
        void shouldThrowUnreadable_whenBytesAreNotAnImage() {
            byte[] notAnImage = "%PDF-1.4 không phải ảnh".getBytes();

            assertThatThrownBy(() -> BoundedImageDecoder.readDimensions(notAnImage))
                    .isInstanceOf(InvalidImageException.class)
                    .extracting(e -> ((InvalidImageException) e).reason())
                    .isEqualTo(InvalidImageException.Reason.UNREADABLE);
        }
    }

    @Nested
    @DisplayName("decode — giải mã có trần")
    class Decode {

        @Test
        @DisplayName("PNG khai 16000×16000 → từ chối TOO_MANY_PIXELS từ header, heap không phình")
        void shouldRejectBeforeDecoding_whenHeaderExceedsPixelCap() {
            // given — 256MP vượt trần 100MP; nếu giải mã thật sẽ cần ~1GB heap
            byte[] bomb = TestImages.pngHeaderOnly(16_000, 16_000);
            Runtime runtime = Runtime.getRuntime();
            long usedBefore = runtime.totalMemory() - runtime.freeMemory();

            // when / then
            assertThatThrownBy(() -> BoundedImageDecoder.decode(bomb, ONE_HUNDRED_MEGAPIXELS, 1024))
                    .isInstanceOf(InvalidImageException.class)
                    .hasMessageContaining("quá lớn")
                    .extracting(e -> ((InvalidImageException) e).reason())
                    .isEqualTo(InvalidImageException.Reason.TOO_MANY_PIXELS);
            long usedAfter = runtime.totalMemory() - runtime.freeMemory();
            assertThat(usedAfter - usedBefore)
                    .as("từ chối từ header thì không được cấp phát bộ đệm điểm ảnh")
                    .isLessThan(50L * 1024 * 1024);
        }

        @Test
        @DisplayName("Ảnh 4000×1000 với cạnh ngắn tối thiểu 250 → giảm mẫu bước 4, ra 1000×250")
        void shouldSubsampleToMinimumShortEdge_whenImageIsLarge() {
            byte[] large = TestImages.solid(4000, 1000, Color.GREEN, "png");

            var decoded = BoundedImageDecoder.decode(large, ONE_HUNDRED_MEGAPIXELS, 250);

            assertThat(decoded.getWidth()).isEqualTo(1000);
            assertThat(decoded.getHeight()).isEqualTo(250);
        }

        @Test
        @DisplayName("Ảnh nhỏ hơn ngưỡng → giải mã nguyên kích thước")
        void shouldKeepFullSize_whenShortEdgeBelowThreshold() {
            byte[] small = TestImages.solid(300, 200, Color.GREEN, "jpg");

            var decoded = BoundedImageDecoder.decode(small, ONE_HUNDRED_MEGAPIXELS, 1024);

            assertThat(decoded.getWidth()).isEqualTo(300);
            assertThat(decoded.getHeight()).isEqualTo(200);
        }

        @Test
        @DisplayName("JPEG 40×20 có EXIF xoay 90° (orientation 6) → ảnh ra đứng 20×40")
        void shouldApplyExifOrientation_whenJpegIsRotated() {
            byte[] portraitPhoto = TestImages.jpegWithExifOrientation(40, 20, 6);

            var decoded = BoundedImageDecoder.decode(portraitPhoto, ONE_HUNDRED_MEGAPIXELS, 1024);

            assertThat(decoded.getWidth()).as("rộng sau khi xoay").isEqualTo(20);
            assertThat(decoded.getHeight()).as("cao sau khi xoay").isEqualTo(40);
        }

        @Test
        @DisplayName("Bytes rác → InvalidImageException UNREADABLE")
        void shouldThrowUnreadable_whenBytesAreGarbage() {
            byte[] garbage = {1, 2, 3, 4, 5, 6, 7, 8};

            assertThatThrownBy(() -> BoundedImageDecoder.decode(garbage, ONE_HUNDRED_MEGAPIXELS, 1024))
                    .isInstanceOf(InvalidImageException.class)
                    .extracting(e -> ((InvalidImageException) e).reason())
                    .isEqualTo(InvalidImageException.Reason.UNREADABLE);
        }
    }
}
