package com.example.chat.chat.note;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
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
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("NoteController — Ghi chú trong hội thoại (feature 027)")
class NoteControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private NoteRepository noteRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String ownerId;
    private String memberId;
    private String outsiderId;
    private String ownerToken;
    private String memberToken;
    private String outsiderToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        noteRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var owner = saveUser("owner", "Quản trị viên");
        var member = saveUser("member", "Thành viên");
        var outsider = saveUser("outsider", "Người ngoài");
        ownerId = owner.getId();
        memberId = member.getId();
        outsiderId = outsider.getId();
        ownerToken = jwt.issue(ownerId, "owner");
        memberToken = jwt.issue(memberId, "member");
        outsiderToken = jwt.issue(outsiderId, "outsider");

        var room = conversationRepo.save(new ConversationEntity(
                "c_" + shortId(), "room", null, "Nhóm ghi chú", ownerId, Instant.now()));
        roomId = room.getId();
        memberRepo.save(new ConversationMemberEntity(roomId, ownerId, "admin", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(roomId, memberId, "member", Instant.now()));

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + shortId();
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private String shortId() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }

    /** Tạo ghi chú trong nhóm bằng [token], trả về payload. */
    private JsonNode createNote(String token, String content) throws Exception {
        String resp = mvc.perform(post("/api/notes")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(
                                Map.of("conversationId", roomId, "content", content))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);
        return json.readTree(resp);
    }

    @Nested
    @DisplayName("POST /api/notes — Tạo ghi chú")
    class Create {

        @Test
        @DisplayName("Tin hệ thống \"đã tạo ghi chú\" kèm senderName = tên người tạo (thông báo không lộ userId)")
        void create_systemNoticeCarriesSenderDisplayName() throws Exception {
            // given/when — chủ nhóm (display name "Quản trị viên") tạo ghi chú
            createNote(ownerToken, "Nhớ nộp báo cáo");

            // then — trong hai event phát ra kênh nhóm, event tin hệ thống phải
            // mang tên người tạo; thiếu nó thì thông báo hiện "u_01K…: …".
            ArgumentCaptor<Object> payloads = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, timeout(2000).atLeastOnce())
                    .publish(eq("chat:room:" + roomId), payloads.capture());

            var systemNotice = payloads.getAllValues().stream()
                    .map(json::valueToTree)
                    .map(node -> (JsonNode) node)
                    .filter(node -> "system".equals(node.path("contentType").asText()))
                    .findFirst();
            assertThat(systemNotice).as("phải có tin hệ thống 'đã tạo ghi chú'").isPresent();
            assertThat(systemNotice.get().path("senderName").asText()).isEqualTo("Quản trị viên");
        }

        @Test
        @DisplayName("Thành viên tạo ghi chú → 200 + lưu DB + sinh tin hệ thống trong khung chat")
        void create_byMember_returnsNoteAndSystemNotice() throws Exception {
            // when
            JsonNode note = createNote(memberToken, "Nhớ mang laptop");

            // then — ghi chú lưu đúng
            assertThat(note.path("content").asText()).isEqualTo("Nhớ mang laptop");
            assertThat(note.path("creatorId").asText()).isEqualTo(memberId);
            assertThat(note.path("creatorDisplayName").asText()).isEqualTo("Thành viên");
            assertThat(note.path("edited").asBoolean()).isFalse();
            assertThat(noteRepo.count()).isEqualTo(1);

            // then — có tin hệ thống để người không mở bảng tin vẫn biết
            assertThat(messageRepo.count())
                    .as("tạo ghi chú phải sinh 1 tin hệ thống trong hội thoại")
                    .isEqualTo(1);
        }

        @Test
        @DisplayName("Người ngoài hội thoại tạo ghi chú → 403 NOT_A_MEMBER")
        void create_byOutsider_returns403() throws Exception {
            mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + outsiderToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("conversationId", roomId, "content", "Xin chào"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(noteRepo.count()).isZero();
        }

        @Test
        @DisplayName("Nội dung rỗng → 400 VALIDATION_FAILED")
        void create_blankContent_returns400() throws Exception {
            mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("conversationId", roomId, "content", "   "))))
                    .andExpect(status().isBadRequest());
        }
    }

    @Nested
    @DisplayName("GET /api/notes — Danh sách cho bảng tin")
    class List {

        @Test
        @DisplayName("SEC-24: Xem bảng tin theo peerId khi hai người chưa từng nhắn → 200 rỗng, KHÔNG tạo hội thoại DM")
        void listByPeer_withoutDm_returnsEmpty_andCreatesNothing() throws Exception {
            long conversationsBefore = conversationRepo.count();

            mvc.perform(get("/api/notes?peerId=" + outsiderId)
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(0));

            assertThat(conversationRepo.count())
                    .as("GET không được sinh ra hội thoại DM")
                    .isEqualTo(conversationsBefore);
        }

        @Test
        @DisplayName("SEC-24: Tạo ghi chú với peerId không tồn tại → 404, không phải 500")
        void createByUnknownPeer_returns404() throws Exception {
            mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    Map.of("peerId", "u_khong_ton_tai", "content", "xin chào"))))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Trả ghi chú mới nhất trước")
        void list_returnsNewestFirst() throws Exception {
            createNote(ownerToken, "Ghi chú cũ");
            createNote(memberToken, "Ghi chú mới");

            String resp = mvc.perform(get("/api/notes?conversationId=" + roomId)
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);

            JsonNode arr = json.readTree(resp);
            assertThat(arr.size()).isEqualTo(2);
            assertThat(arr.get(0).path("content").asText())
                    .as("ghi chú mới nhất phải đứng đầu")
                    .isEqualTo("Ghi chú mới");
        }

        @Test
        @DisplayName("Bảng tin trả avatar tác giả để hiển thị ảnh thật thay chữ cái đầu")
        void list_carriesCreatorAvatar() throws Exception {
            // given — tác giả đã đặt avatar
            var member = userJpa.findById(memberId).orElseThrow();
            member.setAvatarBaseKey("base-key-member");
            member.setAvatarMime("image/png");
            userJpa.save(member);
            createNote(memberToken, "Ghi chú có avatar");
            createNote(ownerToken, "Ghi chú không avatar");

            // when
            String resp = mvc.perform(get("/api/notes?conversationId=" + roomId)
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);

            // then — người có avatar trả URL, người chưa có trả null
            JsonNode arr = json.readTree(resp);
            JsonNode ownerNote = arr.get(0);
            JsonNode memberNote = arr.get(1);
            assertThat(ownerNote.path("creatorAvatar").isNull())
                    .as("tác giả chưa đặt avatar → creatorAvatar null")
                    .isTrue();
            assertThat(memberNote.path("creatorAvatar").path("mediumUrl").asText())
                    .isEqualTo("http://localhost:9000/avatars-test/user/base-key-member/128.png");
        }

        @Test
        @DisplayName("Người ngoài hội thoại đọc danh sách → 403 NOT_A_MEMBER")
        void list_byOutsider_returns403() throws Exception {
            createNote(ownerToken, "Nội bộ");

            mvc.perform(get("/api/notes?conversationId=" + roomId)
                            .header("Authorization", "Bearer " + outsiderToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }
    }

    @Nested
    @DisplayName("PUT /api/notes/{id} — Sửa ghi chú")
    class Update {

        @Test
        @DisplayName("Tác giả sửa → 200 + nội dung mới + cờ đã sửa")
        void update_byAuthor_returnsUpdated() throws Exception {
            String noteId = createNote(memberToken, "Bản đầu").path("id").asText();

            mvc.perform(put("/api/notes/" + noteId)
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("content", "Bản sửa"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.content").value("Bản sửa"))
                    .andExpect(jsonPath("$.edited").value(true));
        }

        // Quản trị viên dọn được nội dung xấu (xoá) nhưng KHÔNG viết lại lời
        // người khác — đây là ranh giới có chủ ý.
        @Test
        @DisplayName("Quản trị viên sửa ghi chú của người khác → 403 ACTION_FORBIDDEN")
        void update_byAdminNotAuthor_returns403() throws Exception {
            String noteId = createNote(memberToken, "Của thành viên").path("id").asText();

            mvc.perform(put("/api/notes/" + noteId)
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("content", "Bị sửa"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ACTION_FORBIDDEN"));

            assertThat(noteRepo.findById(noteId).orElseThrow().getContent())
                    .isEqualTo("Của thành viên");
        }
    }

    @Nested
    @DisplayName("DELETE /api/notes/{id} — Xoá ghi chú")
    class Delete {

        @Test
        @DisplayName("Tác giả xoá ghi chú của mình → 200 + mất khỏi DB")
        void delete_byAuthor_removesNote() throws Exception {
            String noteId = createNote(memberToken, "Tự xoá").path("id").asText();

            mvc.perform(delete("/api/notes/" + noteId)
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isOk());

            assertThat(noteRepo.existsById(noteId)).isFalse();
        }

        @Test
        @DisplayName("Quản trị viên xoá ghi chú của người khác → 200 (dọn được nội dung xấu)")
        void delete_byAdmin_removesOthersNote() throws Exception {
            String noteId = createNote(memberToken, "Nội dung xấu").path("id").asText();

            mvc.perform(delete("/api/notes/" + noteId)
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isOk());

            assertThat(noteRepo.existsById(noteId)).isFalse();
        }

        @Test
        @DisplayName("Ghi chú không tồn tại → 404 NOT_FOUND")
        void delete_missingNote_returns404() throws Exception {
            mvc.perform(delete("/api/notes/note_khongtontai")
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("Ghim ghi chú lên đầu bảng tin")
    class Pin {

        @Test
        @DisplayName("Tạo với pinned=true → ghi chú trả về đã ghim sẵn")
        void create_withPinnedTrue_returnsPinnedNote() throws Exception {
            String resp = mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "conversationId", roomId,
                                    "content", "Ghim ngay khi tạo",
                                    "pinned", true))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(true))
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);

            String noteId = json.readTree(resp).path("id").asText();
            assertThat(noteRepo.findById(noteId).orElseThrow().isPinned()).isTrue();
        }

        @Test
        @DisplayName("Không truyền pinned → mặc định không ghim")
        void create_withoutPinned_defaultsToUnpinned() throws Exception {
            JsonNode note = createNote(memberToken, "Ghi chú thường");

            assertThat(note.path("pinned").asBoolean()).isFalse();
        }

        @Test
        @DisplayName("Tác giả ghim rồi bỏ ghim ghi chú của mình → 200 + cờ đổi theo")
        void setPinned_byAuthor_togglesFlag() throws Exception {
            String noteId = createNote(memberToken, "Của thành viên").path("id").asText();

            mvc.perform(put("/api/notes/" + noteId + "/pin")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("pinned", true))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(true));

            mvc.perform(put("/api/notes/" + noteId + "/pin")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("pinned", false))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(false));

            assertThat(noteRepo.findById(noteId).orElseThrow().isPinned()).isFalse();
        }

        // Quản trị viên KHÔNG sửa được lời người khác nhưng ghim được — ghim là
        // sắp xếp bảng tin, không phải viết lại nội dung.
        @Test
        @DisplayName("Quản trị viên ghim ghi chú của người khác → 200")
        void setPinned_byAdminNotAuthor_returns200() throws Exception {
            String noteId = createNote(memberToken, "Của thành viên").path("id").asText();

            mvc.perform(put("/api/notes/" + noteId + "/pin")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("pinned", true))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(true));
        }

        @Test
        @DisplayName("Người ngoài hội thoại ghim → 403 NOT_A_MEMBER")
        void setPinned_byOutsider_returns403() throws Exception {
            String noteId = createNote(memberToken, "Nội bộ").path("id").asText();

            mvc.perform(put("/api/notes/" + noteId + "/pin")
                            .header("Authorization", "Bearer " + outsiderToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("pinned", true))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(noteRepo.findById(noteId).orElseThrow().isPinned()).isFalse();
        }

        @Test
        @DisplayName("Danh sách bảng tin: ghi chú đã ghim đứng trước ghi chú mới hơn")
        void list_pinnedNoteComesFirst() throws Exception {
            String pinnedId = createNote(ownerToken, "Ghi chú cũ nhưng ghim").path("id").asText();
            createNote(memberToken, "Ghi chú mới hơn");

            mvc.perform(put("/api/notes/" + pinnedId + "/pin")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("pinned", true))))
                    .andExpect(status().isOk());

            String resp = mvc.perform(get("/api/notes?conversationId=" + roomId)
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString(StandardCharsets.UTF_8);

            JsonNode arr = json.readTree(resp);
            assertThat(arr.get(0).path("content").asText())
                    .as("ghi chú đã ghim phải đứng đầu dù được tạo trước")
                    .isEqualTo("Ghi chú cũ nhưng ghim");
        }
    }
}
