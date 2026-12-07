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
import org.mockito.ArgumentCaptor;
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
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.atLeast;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 015 — Integration test cho User avatar (US1 MVP).
 *
 * <p>Mock {@link AvatarStorage} để tránh phụ thuộc MinIO thật; DB Postgres
 * {@code chat_test} đang chạy ngoài. Verify:
 * <ol>
 *   <li>Upload happy path → 200, AvatarDto 4 URL, DB có base_key + mime, storage.put gọi 4 lần.</li>
 *   <li>Sai MIME → 400 UNSUPPORTED_MEDIA_TYPE.</li>
 *   <li>File quá lớn → 400 FILE_TOO_LARGE.</li>
 *   <li>Thiếu JWT → 401.</li>
 *   <li>Đổi lần 2 → row cũ trashed.</li>
 *   <li>Delete idempotent.</li>
 *   <li>{@code GET /api/me} trả {@code avatar} sau upload.</li>
 *   <li>Storage fail giữa chừng → avatar cũ vẫn còn (FR-016).</li>
 * </ol>
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AvatarControllerUserIT {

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

    @BeforeEach
    void clean() throws Exception {
        trashRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        // Đăng ký Alice qua API thực — token được issue chính chủ.
        var body = Map.of("username", "alice", "password", "secret123", "displayName", "Alice");
        var resp = mvc.perform(post("/api/auth/register")
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        var node = json.readTree(resp);
        aliceToken = node.get("token").asText();
        aliceId = node.get("user").get("id").asText();
    }

    @Nested
    @DisplayName("POST /api/me/avatar — Upload avatar user")
    class Upload {

        @Test
        @DisplayName("JPG hợp lệ → 200, trả 4 URL, DB cập nhật, storage.put 4 lần")
        void uploadValidJpeg_returns200WithUrls_andPersists() throws Exception {
            byte[] jpeg = sampleJpeg(512, 512);
            var multipart = new MockMultipartFile("file", "me.jpg", "image/jpeg", jpeg);

            mvc.perform(multipart("/api/me/avatar")
                            .file(multipart)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.smallUrl").value(org.hamcrest.Matchers.endsWith("/64.jpg")))
                    .andExpect(jsonPath("$.mediumUrl").value(org.hamcrest.Matchers.endsWith("/128.jpg")))
                    .andExpect(jsonPath("$.largeUrl").value(org.hamcrest.Matchers.endsWith("/256.jpg")))
                    .andExpect(jsonPath("$.xlargeUrl").value(org.hamcrest.Matchers.endsWith("/512.jpg")));

            var user = userJpa.findById(aliceId).orElseThrow();
            assertThat(user.getAvatarBaseKey()).isNotBlank();
            assertThat(user.getAvatarMime()).isEqualTo("image/jpeg");

            // storage.put gọi đúng 4 lần (4 size).
            verify(storage, times(4)).put(anyString(), any(byte[].class), anyString());
        }

        @Test
        @DisplayName("PDF giả tên .jpg → 400 UNSUPPORTED_MEDIA_TYPE (magic bytes)")
        void uploadPdf_returns400UnsupportedMime() throws Exception {
            byte[] pdf = "%PDF-1.4 fake content".getBytes();
            var multipart = new MockMultipartFile("file", "fake.jpg", "image/jpeg", pdf);

            mvc.perform(multipart("/api/me/avatar")
                            .file(multipart)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("UNSUPPORTED_MEDIA_TYPE"));

            // Không có row DB nào được tạo.
            var user = userJpa.findById(aliceId).orElseThrow();
            assertThat(user.getAvatarBaseKey()).isNull();
        }

        @Test
        @DisplayName("File > 5 MB → 400 FILE_TOO_LARGE")
        void uploadTooLarge_returns400() throws Exception {
            // 5 MB + 1 byte.
            byte[] big = new byte[5 * 1024 * 1024 + 1];
            var multipart = new MockMultipartFile("file", "big.jpg", "image/jpeg", big);

            mvc.perform(multipart("/api/me/avatar")
                            .file(multipart)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FILE_TOO_LARGE"));
        }

        @Test
        @DisplayName("Thiếu JWT → 401 UNAUTHENTICATED")
        void uploadWithoutToken_returns401() throws Exception {
            var multipart = new MockMultipartFile("file", "me.jpg", "image/jpeg",
                    sampleJpeg(128, 128));

            mvc.perform(multipart("/api/me/avatar").file(multipart))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Upload lần 2 → avatar cũ vào avatar_trash, row mới active")
        void uploadTwice_trashesOldVersion() throws Exception {
            var first = new MockMultipartFile("file", "a.jpg", "image/jpeg",
                    sampleJpeg(256, 256));
            mvc.perform(multipart("/api/me/avatar").file(first)
                    .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
            var firstBaseKey = userJpa.findById(aliceId).orElseThrow().getAvatarBaseKey();

            var second = new MockMultipartFile("file", "b.jpg", "image/jpeg",
                    sampleJpeg(256, 256));
            mvc.perform(multipart("/api/me/avatar").file(second)
                    .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
            var secondBaseKey = userJpa.findById(aliceId).orElseThrow().getAvatarBaseKey();

            assertThat(secondBaseKey).isNotEqualTo(firstBaseKey);
            // Row trash chứa version cũ.
            var trashes = trashRepo.findAll();
            assertThat(trashes).hasSize(1);
            assertThat(trashes.get(0).getBaseKey()).isEqualTo(firstBaseKey);
            assertThat(trashes.get(0).getScope()).isEqualTo("user");
        }

        @Test
        @DisplayName("Storage put fail giữa chừng → avatar cũ vẫn active (FR-016)")
        void uploadFailsMidway_keepsOldAvatar() throws Exception {
            // Set avatar lần đầu thành công.
            mvc.perform(multipart("/api/me/avatar")
                            .file(new MockMultipartFile("file", "a.jpg", "image/jpeg",
                                    sampleJpeg(256, 256)))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
            var oldBaseKey = userJpa.findById(aliceId).orElseThrow().getAvatarBaseKey();

            // Lần 2 — cấu hình storage throw IOException ở put thứ 3.
            org.mockito.Mockito.doThrow(new RuntimeException("simulated storage fail"))
                    .when(storage).put(org.mockito.ArgumentMatchers.contains("/256."),
                            any(byte[].class), anyString());

            mvc.perform(multipart("/api/me/avatar")
                            .file(new MockMultipartFile("file", "b.jpg", "image/jpeg",
                                    sampleJpeg(256, 256)))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().is5xxServerError());

            // DB không bị update — avatar cũ vẫn còn.
            assertThat(userJpa.findById(aliceId).orElseThrow().getAvatarBaseKey())
                    .isEqualTo(oldBaseKey);
        }
    }

    @Nested
    @DisplayName("DELETE /api/me/avatar — Xoá avatar user")
    class Delete {

        @Test
        @DisplayName("Có avatar → 204, DB clear, row cũ vào avatar_trash, publish null")
        void deleteWithAvatar_returns204_andTrashes() throws Exception {
            mvc.perform(multipart("/api/me/avatar")
                            .file(new MockMultipartFile("file", "a.jpg", "image/jpeg",
                                    sampleJpeg(128, 128)))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());
            var oldBaseKey = userJpa.findById(aliceId).orElseThrow().getAvatarBaseKey();

            mvc.perform(delete("/api/me/avatar")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            var user = userJpa.findById(aliceId).orElseThrow();
            assertThat(user.getAvatarBaseKey()).isNull();
            assertThat(user.getAvatarMime()).isNull();
            assertThat(trashRepo.findAll()).hasSize(1);
            assertThat(trashRepo.findAll().get(0).getBaseKey()).isEqualTo(oldBaseKey);
        }

        @Test
        @DisplayName("Chưa có avatar → vẫn 204 (idempotent)")
        void deleteWithoutAvatar_returns204Idempotent() throws Exception {
            mvc.perform(delete("/api/me/avatar")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
            assertThat(trashRepo.findAll()).isEmpty();
        }
    }

    @Nested
    @DisplayName("GET /api/me — Avatar trong response")
    class GetMe {

        @Test
        @DisplayName("User chưa có avatar → field avatar = null")
        void getMe_noAvatar_returnsNullField() throws Exception {
            mvc.perform(get("/api/me").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.username").value("alice"))
                    .andExpect(jsonPath("$.avatar").doesNotExist());
        }

        @Test
        @DisplayName("Sau upload → /api/me trả AvatarDto 4 URL")
        void getMe_withAvatar_returnsAvatarDto() throws Exception {
            mvc.perform(multipart("/api/me/avatar")
                            .file(new MockMultipartFile("file", "me.png", "image/png",
                                    samplePng(256, 256)))
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/me").header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.avatar.smallUrl").value(org.hamcrest.Matchers.endsWith("/64.png")))
                    .andExpect(jsonPath("$.avatar.xlargeUrl").value(org.hamcrest.Matchers.endsWith("/512.png")));
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helpers — sinh ảnh test in-memory để tránh phụ thuộc file resource.
    // ─────────────────────────────────────────────────────────────────────

    private static byte[] sampleJpeg(int w, int h) throws Exception {
        var img = solidImage(w, h, Color.BLUE);
        var out = new ByteArrayOutputStream();
        Thumbnails.of(img).size(w, h).outputFormat("jpg").toOutputStream(out);
        return out.toByteArray();
    }

    private static byte[] samplePng(int w, int h) throws Exception {
        var img = solidImage(w, h, Color.GREEN);
        var out = new ByteArrayOutputStream();
        Thumbnails.of(img).size(w, h).outputFormat("png").toOutputStream(out);
        return out.toByteArray();
    }

    private static BufferedImage solidImage(int w, int h, Color color) {
        var img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        var g = img.createGraphics();
        try {
            g.setColor(color);
            g.fillRect(0, 0, w, h);
        } finally {
            g.dispose();
        }
        return img;
    }
}
