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
import java.util.List;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 015 — Integration test cho ROOM avatar (US2) mô phỏng đúng luồng
 * frontend "Tạo nhóm + chọn ảnh".
 *
 * <p>Điểm nhấn: package {@code http} của Flutter khi tạo {@code MultipartFile}
 * KHÔNG set Content-Type → mặc định gửi {@code application/octet-stream} (không
 * phải {@code image/png}). Test dùng đúng content-type này để phản ánh thực tế
 * upload từ app, khác với {@link AvatarControllerUserIT} vốn set MIME chuẩn.
 *
 * <p>Mock {@link AvatarStorage} tránh phụ thuộc MinIO. DB Postgres {@code chat_test}
 * chạy ngoài; TRUNCATE ở {@code @BeforeEach}.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AvatarControllerRoomIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private AvatarTrashRepository trashRepo;

    @MockBean private AvatarStorage storage;

    private String adminToken;   // Alice — người tạo nhóm = admin
    private String memberToken;  // Bob — thành viên thường
    private String bobId;
    private String carolId;

    @BeforeEach
    void clean() throws Exception {
        trashRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        adminToken = register("alice", "Alice").token();
        var bob = register("bob", "Bob");
        var carol = register("carol", "Carol");
        memberToken = bob.token();
        bobId = bob.id();
        carolId = carol.id();
    }

    @Nested
    @DisplayName("POST /api/rooms/{id}/avatar — Upload avatar nhóm")
    class UploadRoomAvatar {

        @Test
        @DisplayName("Người tạo (admin) upload PNG với Content-Type octet-stream → 200, DB lưu avatar")
        void adminUploadPngAsOctetStream_returns200_andPersists() throws Exception {
            // given — Alice tạo nhóm với Bob + Carol
            String roomId = createRoom(adminToken, "Nhóm test", List.of(bobId, carolId));
            // FE thật gửi octet-stream (http package không set Content-Type ảnh)
            var file = new MockMultipartFile("file", "avatar.png",
                    "application/octet-stream", samplePng(512, 512));

            // when / then — upload thành công, trả 4 URL PNG
            mvc.perform(multipart("/api/rooms/" + roomId + "/avatar")
                            .file(file)
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.smallUrl").value(org.hamcrest.Matchers.endsWith("/64.png")))
                    .andExpect(jsonPath("$.xlargeUrl").value(org.hamcrest.Matchers.endsWith("/512.png")));

            // DB conversation có base_key + mime; storage.put gọi 4 lần
            var room = conversationRepo.findById(roomId).orElseThrow();
            assertThat(room.getAvatarBaseKey()).isNotBlank();
            assertThat(room.getAvatarMime()).isEqualTo("image/png");
            verify(storage, times(4)).put(anyString(), any(byte[].class), anyString());
        }

        @Test
        @DisplayName("Sau upload → GET /api/rooms/{id} trả avatar 4 URL")
        void afterUpload_getRoomReturnsAvatar() throws Exception {
            String roomId = createRoom(adminToken, "Nhóm test", List.of(bobId, carolId));
            uploadOctetStreamPng(roomId, adminToken);

            mvc.perform(get("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.avatar.smallUrl").value(org.hamcrest.Matchers.endsWith("/64.png")))
                    .andExpect(jsonPath("$.avatar.xlargeUrl").value(org.hamcrest.Matchers.endsWith("/512.png")));
        }

        @Test
        @DisplayName("Sau upload → GET /api/conversations trả avatar cho room (mọi chỗ hiển thị)")
        void afterUpload_conversationsListReturnsAvatar() throws Exception {
            String roomId = createRoom(adminToken, "Nhóm test", List.of(bobId, carolId));
            uploadOctetStreamPng(roomId, adminToken);

            var resp = mvc.perform(get("/api/conversations")
                            .header("Authorization", "Bearer " + adminToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString();

            // Tìm đúng room vừa tạo trong danh sách, khẳng định avatar không null.
            var arr = json.readTree(resp).path("items");
            var room = java.util.stream.StreamSupport.stream(arr.spliterator(), false)
                    .filter(n -> roomId.equals(n.path("conversationId").asText()))
                    .findFirst()
                    .orElseThrow(() -> new AssertionError("Room không có trong danh sách hội thoại"));
            assertThat(room.path("avatar").path("smallUrl").asText()).endsWith("/64.png");
        }

        // FR-009 (029): đổi ảnh nhóm nay theo cờ allowMemberEditProfile, mặc định
        // tắt — nên thành viên thường vẫn bị chặn, chỉ khác mã lỗi.
        @Test
        @DisplayName("Thành viên thường upload khi cờ đổi ảnh nhóm đang tắt → 403 PERMISSION_DENIED")
        void nonAdminUpload_returns403() throws Exception {
            String roomId = createRoom(adminToken, "Nhóm test", List.of(bobId, carolId));
            var file = new MockMultipartFile("file", "avatar.png",
                    "application/octet-stream", samplePng(256, 256));

            mvc.perform(multipart("/api/rooms/" + roomId + "/avatar")
                            .file(file)
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helpers
    // ─────────────────────────────────────────────────────────────────────

    private record RegisteredUser(String id, String token) {}

    private RegisteredUser register(String username, String displayName) throws Exception {
        var body = Map.of("username", username, "password", "secret123", "displayName", displayName);
        var resp = mvc.perform(post("/api/auth/register")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        var node = json.readTree(resp);
        return new RegisteredUser(node.get("user").get("id").asText(), node.get("token").asText());
    }

    private String createRoom(String token, String name, List<String> memberIds) throws Exception {
        var body = Map.of("name", name, "memberIds", memberIds);
        var resp = mvc.perform(post("/api/rooms")
                        .contentType(MediaType.APPLICATION_JSON)
                        .header("Authorization", "Bearer " + token)
                        .content(json.writeValueAsString(body)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(resp).get("id").asText();
    }

    private void uploadOctetStreamPng(String roomId, String token) throws Exception {
        var file = new MockMultipartFile("file", "avatar.png",
                "application/octet-stream", samplePng(256, 256));
        mvc.perform(multipart("/api/rooms/" + roomId + "/avatar")
                        .file(file)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk());
    }

    private static byte[] samplePng(int w, int h) throws Exception {
        var img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB);
        var g = img.createGraphics();
        try {
            g.setColor(Color.GREEN);
            g.fillRect(0, 0, w, h);
        } finally {
            g.dispose();
        }
        var out = new ByteArrayOutputStream();
        Thumbnails.of(img).size(w, h).outputFormat("png").toOutputStream(out);
        return out.toByteArray();
    }
}
