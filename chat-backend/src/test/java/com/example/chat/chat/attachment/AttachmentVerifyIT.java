package com.example.chat.chat.attachment;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.time.Instant;
import java.util.Map;
import java.util.OptionalLong;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 016 (US3 — FR-007/FR-008/SC-004) — IT kiểm chứng nội dung thật của
 * file upload qua presign TRƯỚC khi gắn vào tin nhắn. Mọi định dạng đều được
 * chấp nhận: mime thật (magic-byte + tên file) GHI ĐÈ khai báo thay vì từ
 * chối; chỉ size vượt limit / object rỗng / mất object mới bị chặn + dọn.
 *
 * <p>StorageClient mock: `headObjectSize`/`readFirstBytes` giả lập nội dung
 * thật trên storage sau khi client PUT.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AttachmentVerifyIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AttachmentRepository attachmentRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        attachmentRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice");
        var bob = saveUser("bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        when(storageClient.generatePresignedUrl(anyString(), anyString()))
                .thenAnswer(inv -> "http://localhost:9000/upload/" + inv.getArgument(0) + "?sig=put");
        when(storageClient.presignGet(anyString(), any()))
                .thenAnswer(inv -> "http://localhost:9000/chat-attachments-test/"
                        + inv.getArgument(0) + "?X-Amz-Signature=test-sig");
    }

    @Nested
    @DisplayName("Gửi tin với attachment upload qua presign")
    class VerifyOnAttach {

        @Test
        @DisplayName("Khai mime image/png nhưng nội dung thật là HTML → vẫn chấp nhận, mime ghi text/html + phân loại file (không giả mạo được ảnh)")
        void fakeMime_acceptedWithRealMimeRecorded() throws Exception {
            byte[] html = "<html><body>evil</body></html>".getBytes();
            String attachmentId = presignAs(aliceToken, "photo.png", "image/png", 1024L);
            String objectKey = objectKeyOf(attachmentId);
            when(storageClient.headObjectSize(objectKey))
                    .thenReturn(OptionalLong.of((long) html.length));
            when(storageClient.readFirstBytes(org.mockito.ArgumentMatchers.eq(objectKey), anyInt()))
                    .thenReturn(html);

            // Magic-byte thắng name hint: mime thật text/html được ghi đè,
            // message phân loại "file" chứ không phải "image".
            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            mvc.perform(asyncDispatch(async)).andExpect(status().isOk());

            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(row.getMime()).isEqualTo("text/html");
            assertThat(row.isVerified()).isTrue();
        }

        @Test
        @DisplayName("Xlsx qua presign (container zip) → ATTACHED với đúng mime spreadsheet nhờ tên file làm hint")
        void xlsxContent_attachedWithSpreadsheetMime() throws Exception {
            byte[] xlsx = xlsxBytes();
            String attachmentId = presignAs(aliceToken, "report.xlsx",
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                    (long) xlsx.length);
            String objectKey = objectKeyOf(attachmentId);
            when(storageClient.headObjectSize(objectKey))
                    .thenReturn(OptionalLong.of((long) xlsx.length));
            when(storageClient.readFirstBytes(org.mockito.ArgumentMatchers.eq(objectKey), anyInt()))
                    .thenReturn(xlsx);

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("file"));

            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(row.getMime()).isEqualTo(
                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet");
        }

        @Test
        @DisplayName("JSON qua presign → ATTACHED với mime application/json (định dạng ngoài bảng map cũ vẫn gửi được)")
        void jsonContent_attachedWithJsonMime() throws Exception {
            byte[] jsonBytes = "{\"key\": \"value\"}".getBytes();
            String attachmentId = presignAs(aliceToken, "data.json",
                    "application/json", (long) jsonBytes.length);
            String objectKey = objectKeyOf(attachmentId);
            when(storageClient.headObjectSize(objectKey))
                    .thenReturn(OptionalLong.of((long) jsonBytes.length));
            when(storageClient.readFirstBytes(org.mockito.ArgumentMatchers.eq(objectKey), anyInt()))
                    .thenReturn(jsonBytes);

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            mvc.perform(asyncDispatch(async)).andExpect(status().isOk());

            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(row.getMime()).isEqualTo("application/json");
        }

        @Test
        @DisplayName("Khai size 1KB nhưng object thật 11MB (> limit ảnh 10MB) → 400 FILE_TOO_LARGE + object bị xoá")
        void oversizedContent_rejectedAndObjectDeleted() throws Exception {
            String attachmentId = presignAs(aliceToken, "big.png", "image/png", 1024L);
            String objectKey = objectKeyOf(attachmentId);
            when(storageClient.headObjectSize(objectKey))
                    .thenReturn(OptionalLong.of(11L * 1024 * 1024));
            when(storageClient.readFirstBytes(org.mockito.ArgumentMatchers.eq(objectKey), anyInt()))
                    .thenReturn(pngBytes());

            sendDmAttachmentExpectingError(attachmentId, "FILE_TOO_LARGE");

            verify(storageClient).delete(objectKey);
            assertThat(messageRepo.count()).isZero();
        }

        @Test
        @DisplayName("Object không tồn tại trên storage (chưa PUT / đã bị GC) → 400 ATTACHMENT_EXPIRED")
        void missingObject_rejectedWithExpiredError() throws Exception {
            String attachmentId = presignAs(aliceToken, "ghost.png", "image/png", 1024L);
            when(storageClient.headObjectSize(anyString())).thenReturn(OptionalLong.empty());

            sendDmAttachmentExpectingError(attachmentId, "ATTACHMENT_EXPIRED");

            assertThat(messageRepo.count()).isZero();
        }

        @Test
        @DisplayName("Nội dung khớp khai báo → 200, row ATTACHED, mime/size ghi giá trị THẬT (FR-008)")
        void validContent_attachedWithVerifiedMetadata() throws Exception {
            byte[] png = pngBytes();
            String attachmentId = presignAs(aliceToken, "ok.png", "image/png", 999_999L);
            String objectKey = objectKeyOf(attachmentId);
            when(storageClient.headObjectSize(objectKey))
                    .thenReturn(OptionalLong.of((long) png.length));
            when(storageClient.readFirstBytes(org.mockito.ArgumentMatchers.eq(objectKey), anyInt()))
                    .thenReturn(png);

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("image"))
                    .andExpect(jsonPath("$.attachment.id").value(attachmentId));

            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(row.isVerified()).isTrue();
            // Size khai 999_999 bị ghi đè bằng size thật từ HEAD (FR-008).
            assertThat(row.getSizeBytes()).isEqualTo(png.length);
            assertThat(row.getMime()).isEqualTo("image/png");
        }
    }

    @Nested
    @DisplayName("Phân loại tệp họ MP4: video ↔ tin thoại")
    class Mp4VideoVersusVoice {

        @Test
        @DisplayName("Video chia sẻ từ hệ thống (khai video/mp4 kèm durationMs, 15MB > hạn mức thoại 10MB) → 200, contentType video")
        void sharedVideoWithDuration_attachedAsVideo() throws Exception {
            // given — video quay màn hình: plugin chia sẻ trả kèm độ dài video
            long screenRecordingSize = 15L * 1024 * 1024;
            String attachmentId = presignAs(aliceToken, "Screen_Recording_20261003.mp4",
                    "video/mp4", screenRecordingSize, 20_000L);
            stubStoredObject(attachmentId, screenRecordingSize, mp4Bytes("isom"));

            // when / then
            sendDmAttachment(attachmentId)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("video"))
                    .andExpect(jsonPath("$.attachment.mime").value("video/mp4"));

            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
        }

        @Test
        @DisplayName("Tin thoại .m4a (khai audio/m4a kèm durationMs, nội dung họ MP4) → 200, contentType audio")
        void voiceM4aWithDuration_attachedAsAudio() throws Exception {
            // given — file ghi âm Android: Tika chỉ nhìn bytes nên thấy như video MP4
            byte[] voice = mp4Bytes("mp42");
            String attachmentId = presignAs(aliceToken, "voice_1759458000000.m4a",
                    "audio/m4a", voice.length, 3_000L);
            stubStoredObject(attachmentId, voice.length, voice);

            // when / then
            sendDmAttachment(attachmentId)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("audio"))
                    .andExpect(jsonPath("$.attachment.mime").value("audio/mp4"));
        }
    }

    // --- helpers ---

    private UserEntity saveUser(String username) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                username, Instant.now()));
    }

    /** Gọi presign (row PENDING verified=false) và trả attachmentId. */
    private String presignAs(String token, String name, String mime, long size)
            throws Exception {
        MvcResult res = mvc.perform(post("/api/attachments/presign")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("name", name, "mime", mime, "size", size))))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(res.getResponse().getContentAsString())
                .get("attachment").get("id").asText();
    }

    /** Như {@link #presignAs(String, String, String, long)} nhưng khai thêm độ dài (video/thoại). */
    private String presignAs(String token, String name, String mime, long size, long durationMs)
            throws Exception {
        MvcResult res = mvc.perform(post("/api/attachments/presign")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("name", name, "mime", mime,
                                "size", size, "durationMs", durationMs))))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(res.getResponse().getContentAsString())
                .get("attachment").get("id").asText();
    }

    private String objectKeyOf(String attachmentId) {
        return attachmentRepo.findById(attachmentId).orElseThrow().getObjectKey();
    }

    /** Giả lập object client đã PUT lên storage: dung lượng thật + vài KB đầu. */
    private void stubStoredObject(String attachmentId, long sizeBytes, byte[] head) {
        String objectKey = objectKeyOf(attachmentId);
        when(storageClient.headObjectSize(objectKey)).thenReturn(OptionalLong.of(sizeBytes));
        when(storageClient.readFirstBytes(org.mockito.ArgumentMatchers.eq(objectKey), anyInt()))
                .thenReturn(head);
    }

    private ResultActions sendDmAttachment(String attachmentId) throws Exception {
        MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                .andExpect(request().asyncStarted())
                .andReturn();
        return mvc.perform(asyncDispatch(async));
    }

    private void sendDmAttachmentExpectingError(String attachmentId, String errorCode)
            throws Exception {
        mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.error").value(errorCode));
    }

    private static byte[] pngBytes() {
        try {
            BufferedImage img = new BufferedImage(8, 8, BufferedImage.TYPE_INT_ARGB);
            var out = new ByteArrayOutputStream();
            ImageIO.write(img, "png", out);
            return out.toByteArray();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    /**
     * Đầu tệp MP4 với hộp {@code ftyp} mang {@code majorBrand} (4 ký tự) — Tika phân
     * loại theo brand: {@code isom} của video thường, {@code mp42} của file ghi âm
     * .m4a trên Android (cả hai được detect thành {@code video/mp4}).
     */
    private static byte[] mp4Bytes(String majorBrand) {
        byte[] head = {
                0, 0, 0, 0x20, 'f', 't', 'y', 'p', 0, 0, 0, 0, 0, 0, 2, 0,
                'i', 's', 'o', 'm', 'i', 's', 'o', '2', 'a', 'v', 'c', '1', 'm', 'p', '4', '1',
                0, 0, 0, 8, 'f', 'r', 'e', 'e'};
        System.arraycopy(majorBrand.getBytes(java.nio.charset.StandardCharsets.US_ASCII),
                0, head, 8, 4);
        return head;
    }

    /**
     * Xlsx tối giản: zip chứa entry `[Content_Types].xml` khai spreadsheet —
     * đủ để Tika (magic-byte + name hint) detect ra mime xlsx như file thật.
     */
    private static byte[] xlsxBytes() {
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
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }
}
