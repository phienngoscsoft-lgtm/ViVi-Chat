package com.example.chat.avatar;

import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import net.coobird.thumbnailator.Thumbnails;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.awt.Color;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.endsWith;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.contains;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Ảnh bìa hồ sơ — {@code POST/DELETE /api/me/cover} và trường {@code cover} trong hồ sơ.
 *
 * <p>Mock {@link AvatarStorage} để không phụ thuộc MinIO thật.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class CoverControllerIT {

    private static final String COVER_URL = "/api/me/cover";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private AvatarTrashRepository trashRepo;

    @MockBean private AvatarStorage storage;

    private String aliceId;
    private String aliceToken;
    private String bobToken;

    @BeforeEach
    void clean() throws Exception {
        trashRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = register("alice");
        aliceToken = alice.get("token").asText();
        aliceId = alice.get("user").get("id").asText();
        bobToken = register("bob").get("token").asText();
    }

    @Nested
    @DisplayName("POST /api/me/cover — đặt ảnh bìa")
    class Upload {

        @Test
        @DisplayName("Ảnh JPG ngang hợp lệ → 200, trả URL 2 cỡ, DB lưu ảnh bìa, storage ghi 2 object")
        void uploadValidJpeg_returns200WithUrls_andPersists() throws Exception {
            mvc.perform(multipart(COVER_URL)
                            .file(coverFile("cover.jpg", "image/jpeg", sampleImage(1800, 600, "jpg")))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.regularUrl").value(endsWith("/720.jpg")))
                    .andExpect(jsonPath("$.largeUrl").value(endsWith("/1500.jpg")));

            var alice = userJpa.findById(aliceId).orElseThrow();
            assertThat(alice.getCoverBaseKey()).isNotBlank();
            assertThat(alice.getCoverMime()).isEqualTo("image/jpeg");
            verify(storage, times(2)).put(contains("cover/"), any(byte[].class), eq("image/jpeg"));
        }

        @Test
        @DisplayName("Ảnh PNG (client tự cắt) → vẫn lưu thành JPEG")
        void uploadPng_isStoredAsJpeg() throws Exception {
            mvc.perform(multipart(COVER_URL)
                            .file(coverFile("cover.png", "image/png", sampleImage(1500, 500, "png")))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.largeUrl").value(endsWith("/1500.jpg")));

            assertThat(userJpa.findById(aliceId).orElseThrow().getCoverMime()).isEqualTo("image/jpeg");
        }

        @Test
        @DisplayName("PDF giả tên .jpg → 400 UNSUPPORTED_MEDIA_TYPE, ảnh bìa không đổi")
        void uploadPdf_returns400_andKeepsNoCover() throws Exception {
            mvc.perform(multipart(COVER_URL)
                            .file(coverFile("fake.jpg", "image/jpeg", "%PDF-1.4 fake".getBytes()))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("UNSUPPORTED_MEDIA_TYPE"));

            assertThat(userJpa.findById(aliceId).orElseThrow().getCoverBaseKey()).isNull();
        }

        @Test
        @DisplayName("File > 5 MB → 400 FILE_TOO_LARGE")
        void uploadTooLarge_returns400() throws Exception {
            byte[] tooLarge = new byte[5 * 1024 * 1024 + 1];

            mvc.perform(multipart(COVER_URL)
                            .file(coverFile("big.jpg", "image/jpeg", tooLarge))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FILE_TOO_LARGE"));
        }

        @Test
        @DisplayName("Thiếu JWT → 401")
        void uploadWithoutToken_returns401() throws Exception {
            mvc.perform(multipart(COVER_URL)
                            .file(coverFile("cover.jpg", "image/jpeg", sampleImage(900, 300, "jpg"))))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Đổi ảnh bìa lần 2 → bản cũ vào hàng chờ dọn với scope 'cover'")
        void uploadTwice_trashesOldCoverWithCoverScope() throws Exception {
            uploadAliceCover();
            var firstBaseKey = userJpa.findById(aliceId).orElseThrow().getCoverBaseKey();

            uploadAliceCover();

            var trashed = trashRepo.findAll();
            assertThat(trashed).hasSize(1);
            assertThat(trashed.get(0).getBaseKey()).isEqualTo(firstBaseKey);
            assertThat(trashed.get(0).getScope()).isEqualTo("cover");
        }

        @Test
        @DisplayName("Storage lỗi giữa chừng → ảnh bìa cũ vẫn giữ nguyên")
        void uploadFailsMidway_keepsOldCover() throws Exception {
            uploadAliceCover();
            var oldBaseKey = userJpa.findById(aliceId).orElseThrow().getCoverBaseKey();
            doThrow(new RuntimeException("simulated storage fail"))
                    .when(storage).put(contains("/1500."), any(byte[].class), anyString());

            mvc.perform(multipart(COVER_URL)
                            .file(coverFile("b.jpg", "image/jpeg", sampleImage(900, 300, "jpg")))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().is5xxServerError());

            assertThat(userJpa.findById(aliceId).orElseThrow().getCoverBaseKey()).isEqualTo(oldBaseKey);
        }
    }

    @Nested
    @DisplayName("DELETE /api/me/cover — gỡ ảnh bìa")
    class Delete {

        @Test
        @DisplayName("Đang có ảnh bìa → 204, DB xoá ảnh bìa, bản cũ vào hàng chờ dọn")
        void deleteWithCover_returns204_andTrashes() throws Exception {
            uploadAliceCover();

            mvc.perform(delete(COVER_URL).header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            var alice = userJpa.findById(aliceId).orElseThrow();
            assertThat(alice.getCoverBaseKey()).isNull();
            assertThat(alice.getCoverMime()).isNull();
            assertThat(trashRepo.findAll()).extracting(AvatarTrashEntity::getScope).containsExactly("cover");
        }

        @Test
        @DisplayName("Chưa có ảnh bìa → vẫn 204 (idempotent), không tạo bản ghi rác")
        void deleteWithoutCover_returns204Idempotent() throws Exception {
            mvc.perform(delete(COVER_URL).header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            assertThat(trashRepo.findAll()).isEmpty();
        }
    }

    @Nested
    @DisplayName("Ảnh bìa trong hồ sơ")
    class InProfile {

        @Test
        @DisplayName("Người khác mở hồ sơ (GET /api/users/{id}) → thấy URL ảnh bìa")
        void otherUserViewsProfile_seesCoverUrls() throws Exception {
            uploadAliceCover();

            mvc.perform(get("/api/users/" + aliceId).header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.cover.regularUrl").value(endsWith("/720.jpg")))
                    .andExpect(jsonPath("$.cover.largeUrl").value(endsWith("/1500.jpg")));
        }

        @Test
        @DisplayName("Chưa đặt ảnh bìa → GET /api/me không có trường cover")
        void noCover_meHasNoCoverField() throws Exception {
            mvc.perform(get("/api/me").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.cover").doesNotExist());
        }
    }

    // ─────────────────────────────────────────────────────────────────────

    private com.fasterxml.jackson.databind.JsonNode register(String username) throws Exception {
        var body = Map.of("username", username, "password", "secret123", "displayName", username);
        var response = mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(response);
    }

    private void uploadAliceCover() throws Exception {
        mvc.perform(multipart(COVER_URL)
                        .file(coverFile("cover.jpg", "image/jpeg", sampleImage(900, 300, "jpg")))
                        .header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isOk());
    }

    private static MockMultipartFile coverFile(String name, String contentType, byte[] bytes) {
        return new MockMultipartFile("file", name, contentType, bytes);
    }

    private static byte[] sampleImage(int width, int height, String format) throws Exception {
        var image = new BufferedImage(width, height, BufferedImage.TYPE_INT_RGB);
        var graphics = image.createGraphics();
        try {
            graphics.setColor(Color.ORANGE);
            graphics.fillRect(0, 0, width, height);
        } finally {
            graphics.dispose();
        }
        var out = new ByteArrayOutputStream();
        Thumbnails.of(image).scale(1).outputFormat(format).toOutputStream(out);
        return out.toByteArray();
    }
}
