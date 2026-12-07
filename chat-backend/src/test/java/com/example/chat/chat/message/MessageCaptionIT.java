package com.example.chat.chat.message;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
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
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Caption — gửi ảnh/tệp KÈM lời nhắn trong cùng một tin (giống Zalo).
 *
 * <p>Trước đây mọi nhóm nội dung loại trừ nhau tuyệt đối nên `text` +
 * `attachment` bị chặn bằng 400 CONFLICTING_FIELDS. Nay chỉ attachment được
 * kèm text; các thẻ tự đủ nghĩa (sticker, danh thiếp, nhắc hẹn, vị trí, bình
 * chọn) vẫn loại trừ text vì không có chỗ hiển thị.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class MessageCaptionIT {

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
        bobId = saveUser("bob").getId();
        aliceToken = jwt.issue(alice.getId(), "alice");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        when(storageClient.generatePresignedUrl(anyString(), anyString()))
                .thenAnswer(inv -> "http://localhost:9000/upload/" + inv.getArgument(0) + "?sig=put");
        when(storageClient.presignGet(anyString(), any()))
                .thenAnswer(inv -> "http://localhost:9000/chat-attachments-test/"
                        + inv.getArgument(0) + "?X-Amz-Signature=test-sig");
    }

    @Nested
    @DisplayName("POST /api/chat/dm/{peerId}/messages — attachment kèm text")
    class AttachmentWithCaption {

        @Test
        @DisplayName("Ảnh kèm lời nhắn → 200, contentType=image và text giữ nguyên làm caption")
        void imageWithCaption_returns200WithTextKept() throws Exception {
            // given — ảnh đã upload xong qua presign
            String attachmentId = uploadedImage("anh-nghi-mat.png");

            // when — gửi ảnh kèm lời nhắn trong CÙNG một tin
            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "text", "Ảnh chuyến đi tuần trước nhé",
                                    "attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("image"))
                    .andExpect(jsonPath("$.text").value("Ảnh chuyến đi tuần trước nhé"))
                    .andExpect(jsonPath("$.attachment.id").value(attachmentId));

            assertThat(messageRepo.count())
                    .as("Caption phải nằm chung một tin với ảnh, không tách thành 2 tin")
                    .isEqualTo(1);
        }

        @Test
        @DisplayName("Tệp kèm lời nhắn → 200, contentType=file và text giữ nguyên")
        void fileWithCaption_returns200WithTextKept() throws Exception {
            String attachmentId = uploadedFile("bao-gia.json", "application/json");

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "text", "Báo giá bản mới nhất",
                                    "attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("file"))
                    .andExpect(jsonPath("$.text").value("Báo giá bản mới nhất"));
        }

        @Test
        @DisplayName("Ảnh không kèm text → 200, text null (không đổi hành vi cũ)")
        void imageWithoutCaption_returns200WithNullText() throws Exception {
            String attachmentId = uploadedImage("khong-loi-nhan.png");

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
                    .andExpect(jsonPath("$.text").doesNotExist());
        }
    }

    @Nested
    @DisplayName("Trả lời một tin đính kèm không có lời nhắn")
    class ReplyToAttachmentWithoutCaption {

        @Test
        @DisplayName("Trả lời tệp không có lời nhắn → replyTo.snippet là \"[Tài liệu] tên_file\"")
        void replyToFileWithoutCaption_snippetDescribesFile() throws Exception {
            // given — Alice gửi tệp, không kèm chữ nào
            String attachmentId = uploadedFile("bao-gia-thang-8.json", "application/json");
            MvcResult sent = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            String fileMessageId = json.readTree(
                            mvc.perform(asyncDispatch(sent)).andReturn().getResponse().getContentAsString())
                    .get("id").asText();

            // when — Alice trả lời chính tin tệp đó
            MvcResult reply = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "text", "bản này chốt nhé",
                                    "replyToMessageId", fileMessageId))))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then — trích dẫn mô tả được tin gốc, không phải chuỗi rỗng
            mvc.perform(asyncDispatch(reply))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.replyTo.messageId").value(fileMessageId))
                    .andExpect(jsonPath("$.replyTo.snippet").value("[Tài liệu] bao-gia-thang-8.json"));
        }

        @Test
        @DisplayName("Trả lời ảnh không có lời nhắn → replyTo.snippet là \"[Hình ảnh]\"")
        void replyToImageWithoutCaption_snippetDescribesImage() throws Exception {
            String attachmentId = uploadedImage("khong-loi-nhan.png");
            MvcResult sent = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("attachment", Map.of("attachmentId", attachmentId)))))
                    .andExpect(request().asyncStarted())
                    .andReturn();
            String imageMessageId = json.readTree(
                            mvc.perform(asyncDispatch(sent)).andReturn().getResponse().getContentAsString())
                    .get("id").asText();

            MvcResult reply = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "text", "ảnh đẹp đấy",
                                    "replyToMessageId", imageMessageId))))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(reply))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.replyTo.snippet").value("[Hình ảnh]"));
        }
    }

    @Nested
    @DisplayName("Các nhóm nội dung khác vẫn loại trừ text")
    class OtherGroupsStillExclusive {

        @Test
        @DisplayName("Vừa text vừa stickerId → 400 CONFLICTING_FIELDS")
        void textWithSticker_returns400() throws Exception {
            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "text", "gửi kèm sticker",
                                    "stickerId", "stk_khong_ton_tai"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CONFLICTING_FIELDS"));
        }

        @Test
        @DisplayName("Attachment + sticker (2 nhóm nội dung) → 400 CONFLICTING_FIELDS")
        void attachmentWithSticker_returns400() throws Exception {
            String attachmentId = uploadedImage("anh.png");

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "attachment", Map.of("attachmentId", attachmentId),
                                    "stickerId", "stk_khong_ton_tai"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CONFLICTING_FIELDS"));
        }

        @Test
        @DisplayName("Không có nhóm nội dung nào → 400 EMPTY_MESSAGE")
        void emptyRequest_returns400() throws Exception {
            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{}"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("EMPTY_MESSAGE"));
        }
    }

    // --- helpers ---

    private UserEntity saveUser(String username) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                username, Instant.now()));
    }

    /** Presign + giả lập object đã nằm trên storage → attachmentId sẵn sàng gắn tin. */
    private String uploadedAttachment(String name, String mime, byte[] content) throws Exception {
        MvcResult res = mvc.perform(post("/api/attachments/presign")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("name", name, "mime", mime, "size", content.length))))
                .andExpect(status().isOk())
                .andReturn();
        String attachmentId = json.readTree(res.getResponse().getContentAsString())
                .get("attachment").get("id").asText();

        String objectKey = attachmentRepo.findById(attachmentId).orElseThrow().getObjectKey();
        when(storageClient.headObjectSize(objectKey))
                .thenReturn(OptionalLong.of((long) content.length));
        when(storageClient.readFirstBytes(eq(objectKey), anyInt())).thenReturn(content);
        return attachmentId;
    }

    private String uploadedImage(String name) throws Exception {
        return uploadedAttachment(name, "image/png", pngBytes());
    }

    private String uploadedFile(String name, String mime) throws Exception {
        return uploadedAttachment(name, mime, "{\"gia\": 1000}".getBytes());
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
}
