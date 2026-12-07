package com.example.chat.chat.attachment;

import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.ApiException;
import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.mock.web.MockMultipartFile;

import javax.imageio.ImageIO;
import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

/**
 * Feature 008 — Unit test cho {@link AttachmentService}. Mock {@link StorageClient}
 * để boundary với MinIO; dùng Tika thật để verify magic-byte detect. Không
 * khởi động Spring context — chạy nhanh.
 *
 * <p>Convention: {@code @DisplayName} tiếng Việt mô tả hành vi nghiệp vụ; tổ
 * chức bằng {@code @Nested} theo nhóm (Happy / Chấp nhận mọi định dạng /
 * Validation size / Edge case).
 */
class AttachmentServiceTest {

    private static final String UPLOADER_ID = "u_test";

    private AttachmentService service;
    private RecordingStorageClient storage;
    private AttachmentRepository attachmentRepo;

    @BeforeEach
    void setUp() {
        var storageCfg = new AppProperties.Storage(
                "http://localhost:9000",
                "us-east-1",
                "chat-attachments",
                "minioadmin",
                "minioadmin",
                "http://localhost:9000/chat-attachments",
                10,
                25,
                50,
                10,
                15,
                5);
        var props = new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 60, 30, 5),
                new AppProperties.Cors(List.of()),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                storageCfg,
                new AppProperties.ReadReceipts(50));
        storage = new RecordingStorageClient();
        // Mock repository — unit test không chạm DB; save trả lại entity như JPA.
        attachmentRepo = org.mockito.Mockito.mock(AttachmentRepository.class);
        org.mockito.Mockito.when(attachmentRepo.save(org.mockito.Mockito.any()))
                .thenAnswer(inv -> inv.getArgument(0));
        service = new AttachmentService(
                storage, props, attachmentRepo, new AttachmentUrlSigner(storage, props),
                org.mockito.Mockito.mock(RoomHistoryVisibility.class));
    }

    @Nested
    @DisplayName("Happy path")
    class Happy {

        @Test
        @DisplayName("Upload PNG hợp lệ → trả URL + width/height từ ImageIO")
        void uploadPng_returnsUrlAndDimensions() throws IOException {
            byte[] png = pngBytes(120, 80);
            var file = new MockMultipartFile(
                    "file", "test.png", "image/png", png);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("image/png");
            assertThat(res.size()).isEqualTo(png.length);
            assertThat(res.width()).isEqualTo(120);
            assertThat(res.height()).isEqualTo(80);
            assertThat(res.url()).startsWith("http://localhost:9000/chat-attachments/img/");
            assertThat(res.url()).contains(".png?");
            assertThat(res.name()).isEqualTo("test.png");
            assertThat(res.durationMs()).isNull();
            assertThat(storage.uploads).hasSize(1);
            assertThat(storage.uploads.get(0).contentType).isEqualTo("image/png");
        }

        @Test
        @DisplayName("Upload JPEG hợp lệ → URL có prefix `img/`")
        void uploadJpeg_returnsUrlInImagePrefix() throws IOException {
            byte[] jpg = jpegBytes(50, 50);
            var file = new MockMultipartFile(
                    "file", "photo.jpg", "image/jpeg", jpg);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("image/jpeg");
            assertThat(res.url()).contains("/img/").contains(".jpg?");
        }

        @Test
        @DisplayName("Client gửi sai Content-Type vẫn detect đúng qua magic-byte")
        void clientFakeContentType_detectByMagicByte() throws IOException {
            byte[] png = pngBytes(10, 10);
            // Client cố gửi text/plain nhưng bytes là PNG → Tika detect PNG.
            var file = new MockMultipartFile(
                    "file", "fake.txt", "text/plain", png);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("image/png");
        }

        @Test
        @DisplayName("Upload PDF hợp lệ → URL có prefix `file/`, width/height null")
        void uploadPdf_returnsUrlInFilePrefix() {
            byte[] pdf = pdfBytes();
            var file = new MockMultipartFile(
                    "file", "report.pdf", "application/pdf", pdf);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("application/pdf");
            assertThat(res.url()).contains("/file/").contains(".pdf?");
            assertThat(res.width()).isNull();
            assertThat(res.height()).isNull();
            assertThat(res.name()).isEqualTo("report.pdf");
        }
    }

    @Nested
    @DisplayName("Chấp nhận mọi định dạng")
    class AcceptAllFormats {

        @Test
        @DisplayName("Upload HTML → chấp nhận, mime text/html, prefix `file/`")
        void uploadHtml_acceptedAsFile() {
            byte[] html = "<html><body>x</body></html>".getBytes();
            var file = new MockMultipartFile(
                    "file", "page.html", "text/html", html);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("text/html");
            assertThat(res.url()).contains("/file/");
        }

        @Test
        @DisplayName("Upload xlsx (container zip) → detect đúng mime spreadsheet nhờ tên file")
        void uploadXlsx_detectedBySpreadsheetMimeViaNameHint() throws IOException {
            var file = new MockMultipartFile(
                    "file", "report.xlsx",
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                    xlsxBytes());

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo(
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
            assertThat(res.url()).contains("/file/").contains(".xlsx?");
        }

        @Test
        @DisplayName("Upload JSON → detect application/json nhờ tên file, objectKey giữ đuôi .json")
        void uploadJson_detectedByNameHint() {
            byte[] json = "{\"key\": \"value\"}".getBytes();
            var file = new MockMultipartFile(
                    "file", "data.json", "application/json", json);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("application/json");
            assertThat(res.url()).contains("/file/").contains(".json?");
        }

        @Test
        @DisplayName("Binary lạ không nhận diện được → chấp nhận với application/octet-stream, đuôi lấy từ tên file")
        void uploadUnknownBinary_acceptedAsOctetStream() {
            byte[] blob = {0x00, 0x01, 0x02, 0x7f, 0x42, 0x00, 0x13};
            var file = new MockMultipartFile(
                    "file", "firmware.bin", "application/octet-stream", blob);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("application/octet-stream");
            assertThat(res.url()).contains("/file/").contains(".bin?");
        }

        @Test
        @DisplayName("File HTML đội lốt đuôi .png → magic-byte thắng, mime ghi text/html (không giả mạo được ảnh)")
        void htmlDisguisedAsPng_magicByteWins() {
            byte[] html = "<html><body>evil</body></html>".getBytes();
            var file = new MockMultipartFile(
                    "file", "photo.png", "image/png", html);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.mime()).isEqualTo("text/html");
            assertThat(res.url()).contains("/file/");
        }
    }

    @Nested
    @DisplayName("SEC-08 — không giải mã ảnh chỉ để lấy kích thước")
    class ImageSizeFromHeader {

        @Test
        @DisplayName("PNG khai 16000×16000 nhưng không có điểm ảnh → width/height đọc từ header, không giải mã")
        void pngHeaderOnly_dimensionsFromHeader() throws Exception {
            // Giải mã thật thì ném lỗi "thiếu IDAT" và trả width null như code cũ;
            // có 16000 nghĩa là chỉ đọc header — không thể bung ảnh 768MB vào heap.
            byte[] headerOnly = com.example.chat.common.TestImages.pngHeaderOnly(16_000, 16_000);
            var file = new MockMultipartFile("file", "bom.png", "image/png", headerOnly);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.width()).isEqualTo(16_000);
            assertThat(res.height()).isEqualTo(16_000);
        }
    }

    @Nested
    @DisplayName("Validation size")
    class ValidationSize {

        @Test
        @DisplayName("Image > 10MB → 400 FILE_TOO_LARGE")
        void imageTooLarge_throws400() throws IOException {
            // PNG zero-fill compress quá tốt → pad bytes thừa sau magic byte
            // để Tika vẫn detect image/png mà size vượt 10MB.
            byte[] valid = pngBytes(10, 10);
            byte[] big = new byte[11 * 1024 * 1024 + 1];
            System.arraycopy(valid, 0, big, 0, valid.length);
            var file = new MockMultipartFile(
                    "file", "huge.png", "image/png", big);

            assertThatThrownBy(() -> service.upload(file, UPLOADER_ID))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("FILE_TOO_LARGE");
        }

        @Test
        @DisplayName("File generic > 50MB → 400 FILE_TOO_LARGE")
        void fileTooLarge_throws400() {
            // PDF header `%PDF-` ở đầu → Tika detect application/pdf; pad bytes
            // để vượt 50MB.
            byte[] valid = pdfBytes();
            byte[] big = new byte[51 * 1024 * 1024 + 1];
            System.arraycopy(valid, 0, big, 0, valid.length);
            var file = new MockMultipartFile(
                    "file", "huge.pdf", "application/pdf", big);

            assertThatThrownBy(() -> service.upload(file, UPLOADER_ID))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("FILE_TOO_LARGE");
        }
    }

    @Nested
    @DisplayName("Edge case")
    class EdgeCase {

        @Test
        @DisplayName("File rỗng → 400 EMPTY_FILE")
        void emptyFile_throws400() {
            var file = new MockMultipartFile(
                    "file", "empty.png", "image/png", new byte[0]);

            assertThatThrownBy(() -> service.upload(file, UPLOADER_ID))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("EMPTY_FILE");
        }

        @Test
        @DisplayName("Tên file có ký tự lạ → sanitize trong response.name")
        void weirdName_sanitized() throws IOException {
            byte[] png = pngBytes(5, 5);
            var file = new MockMultipartFile(
                    "file", "../../etc/passwd.png", "image/png", png);

            var res = service.upload(file, UPLOADER_ID);

            assertThat(res.name()).doesNotContain("/").doesNotContain("\\");
        }
    }

    @Nested
    @DisplayName("Pre-signed URL flow")
    class PresignedUrl {

        @Test
        @DisplayName("Sinh URL upload ảnh hợp lệ → trả về URL pre-signed & metadata đúng")
        void getPresignedUrl_image_returnsSuccess() {
            var req = new AttachmentDtos.PresignRequest(
                    "avatar.png", "image/png", 1024L, 200, 200, null);

            var res = service.getPresignedUrl(req, UPLOADER_ID);

            assertThat(res.uploadUrl()).startsWith("http://localhost:9000/chat-attachments/img/");
            assertThat(res.uploadUrl()).contains("?signature=mocked");
            assertThat(res.attachment().mime()).isEqualTo("image/png");
            assertThat(res.attachment().size()).isEqualTo(1024L);
            assertThat(res.attachment().width()).isEqualTo(200);
            assertThat(res.attachment().height()).isEqualTo(200);
            assertThat(res.attachment().url()).startsWith("http://localhost:9000/chat-attachments/img/");
            assertThat(res.attachment().url()).contains(".png?");
        }

        @Test
        @DisplayName("Mime type rỗng → 400 INVALID_MIME")
        void emptyMime_throws400() {
            var req = new AttachmentDtos.PresignRequest(
                    "test.zip", " ", 1024L, null, null, null);

            assertThatThrownBy(() -> service.getPresignedUrl(req, UPLOADER_ID))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("INVALID_MIME");
        }

        @Test
        @DisplayName("Mime bất kỳ (kể cả exe) → chấp nhận, phân loại FILE với prefix `file/`")
        void anyMime_accepted() {
            var req = new AttachmentDtos.PresignRequest(
                    "tool.exe", "application/x-msdownload", 1024L, null, null, null);

            var res = service.getPresignedUrl(req, UPLOADER_ID);

            assertThat(res.attachment().mime()).isEqualTo("application/x-msdownload");
            assertThat(res.uploadUrl()).contains("/file/");
            // Mime ngoài bảng guessExtension → đuôi objectKey lấy từ tên file.
            assertThat(res.attachment().url()).contains(".exe?");
        }

        @Test
        @DisplayName("File size > limit → 400 FILE_TOO_LARGE")
        void fileTooLarge_throws400() {
            var req = new AttachmentDtos.PresignRequest(
                    "movie.mp4", "video/mp4", 30 * 1024L * 1024L + 1, null, null, null);

            assertThatThrownBy(() -> service.getPresignedUrl(req, UPLOADER_ID))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("FILE_TOO_LARGE");
        }

        @Test
        @DisplayName("File size <= 0 → 400 EMPTY_FILE")
        void emptyFile_throws400() {
            var req = new AttachmentDtos.PresignRequest(
                    "empty.txt", "text/plain", 0L, null, null, null);

            assertThatThrownBy(() -> service.getPresignedUrl(req, UPLOADER_ID))
                    .isInstanceOf(ApiException.class)
                    .extracting("code").isEqualTo("EMPTY_FILE");
        }
    }

    // --- helpers ---

    private static byte[] pngBytes(int w, int h) throws IOException {
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_ARGB);
        var g = img.createGraphics();
        g.setColor(Color.RED);
        g.fillRect(0, 0, w, h);
        g.dispose();
        try (var out = new ByteArrayOutputStream()) {
            ImageIO.write(img, "png", out);
            return out.toByteArray();
        }
    }

    /**
     * Xlsx tối giản: zip chứa entry `[Content_Types].xml` khai spreadsheet —
     * đủ để Tika (magic-byte + name hint) detect ra mime xlsx như file thật.
     */
    private static byte[] xlsxBytes() throws IOException {
        try (var out = new ByteArrayOutputStream();
             var zip = new java.util.zip.ZipOutputStream(out)) {
            zip.putNextEntry(new java.util.zip.ZipEntry("[Content_Types].xml"));
            zip.write(("<?xml version=\"1.0\"?><Types "
                    + "xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
                    + "<Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd"
                    + ".openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/></Types>")
                    .getBytes());
            zip.closeEntry();
            zip.finish();
            return out.toByteArray();
        }
    }

    /** Minimal valid PDF (header `%PDF-` đủ cho Tika detect). */
    private static byte[] pdfBytes() {
        // Header + EOF marker là đủ cho Tika; nội dung không cần parse được.
        String pdf = "%PDF-1.4\n1 0 obj<<>>endobj\nxref\n0 1\n0000000000 65535 f \n"
                + "trailer<</Size 1>>\nstartxref\n0\n%%EOF";
        return pdf.getBytes();
    }

    private static byte[] jpegBytes(int w, int h) throws IOException {
        BufferedImage img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        var g = img.createGraphics();
        g.setColor(Color.BLUE);
        g.fillRect(0, 0, w, h);
        g.dispose();
        try (var out = new ByteArrayOutputStream()) {
            ImageIO.write(img, "jpg", out);
            return out.toByteArray();
        }
    }

    /** Spy: ghi nhận mọi cuộc gọi upload để assert nội dung. */
    private static class RecordingStorageClient implements StorageClient {
        @Override
        public java.io.InputStream open(String objectKey) {
            throw new UnsupportedOperationException();
        }

        record Call(String key, byte[] bytes, String contentType) {}
        final List<Call> uploads = new ArrayList<>();
        final List<String> deletedKeys = new java.util.ArrayList<>();

        @Override
        public String upload(String objectKey, byte[] bytes, String contentType) {
            uploads.add(new Call(objectKey, bytes, contentType));
            return "http://localhost:9000/chat-attachments/" + objectKey;
        }

        @Override
        public void upload(String objectKey, java.io.InputStream content, long size, String contentType) {
            try {
                uploads.add(new Call(objectKey, content.readAllBytes(), contentType));
            } catch (java.io.IOException e) {
                throw new java.io.UncheckedIOException(e);
            }
        }

        @Override
        public String generatePresignedUrl(String objectKey, String contentType) {
            return "http://localhost:9000/chat-attachments/" + objectKey + "?signature=mocked";
        }

        @Override
        public void delete(String objectKey) {
            deletedKeys.add(objectKey);
        }

        @Override
        public String presignGet(String objectKey, java.time.Duration ttl) {
            return "http://localhost:9000/chat-attachments/" + objectKey + "?X-Amz-Signature=mocked-get";
        }

        @Override
        public java.util.OptionalLong headObjectSize(String objectKey) {
            return java.util.OptionalLong.empty();
        }

        @Override
        public byte[] readFirstBytes(String objectKey, int maxBytes) {
            return null;
        }
    }
}
