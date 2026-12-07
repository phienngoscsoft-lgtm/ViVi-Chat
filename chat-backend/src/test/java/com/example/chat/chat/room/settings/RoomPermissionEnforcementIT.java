package com.example.chat.chat.room.settings;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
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
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 029 — Các cờ CHẶN THẬT, không chỉ lưu và đọc lại được giá trị.
 *
 * <p>Mỗi test ở đây tắt một cờ rồi gọi đúng endpoint mà cờ đó chi phối, và kiểm
 * cả ba nhánh quan trọng: thành viên thường bị chặn, quản trị viên vẫn qua, và
 * bật lại thì thành viên thường làm được ngay.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomPermissionEnforcementIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private RoomSettingsRepository settingsRepo;
    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity admin;
    private UserEntity member;
    private String adminToken;
    private String memberToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        settingsRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        admin = saveUser("admin029e", "Trưởng nhóm");
        member = saveUser("member029e", "Thành viên");
        adminToken = jwt.issue(admin.getId(), admin.getUsername());
        memberToken = jwt.issue(member.getId(), member.getUsername());
        roomId = saveRoom();
    }

    @Nested
    @DisplayName("Cờ gửi tin nhắn (khoá nhóm)")
    class SendMessageFlag {

        // FR-013 + SC: tin bị từ chối KHÔNG được để lại dấu vết nào trong CSDL.
        @Test
        @DisplayName("Nhóm bị khoá, thành viên thường gửi tin → 403 và không tin nào lọt vào CSDL")
        void send_whenRoomLocked_returns403AndPersistsNothing() throws Exception {
            // given
            setFlag(settings -> settings.setAllowMemberSendMessage(false));
            int before = countMessages();

            // when / then
            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(textMessage("xin chào")))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));

            assertThat(countMessages()).as("không tin nào được persist").isEqualTo(before);
        }

        // FR-008: quản trị viên không bị cờ chi phối.
        @Test
        @DisplayName("Nhóm bị khoá, quản trị viên gửi tin → 200")
        void send_whenRoomLocked_adminStillAllowed() throws Exception {
            setFlag(settings -> settings.setAllowMemberSendMessage(false));

            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(textMessage("thông báo")))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Mở khoá lại → thành viên thường gửi được ngay, không cần khởi động lại")
        void send_afterUnlock_memberAllowedImmediately() throws Exception {
            setFlag(settings -> settings.setAllowMemberSendMessage(false));
            setFlag(settings -> settings.setAllowMemberSendMessage(true));

            mvc.perform(post("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(textMessage("đã mở lại")))
                    .andExpect(status().isOk());
        }

        // FR-013a: khoá chỉ chặn TIN NHẮN.
        @Test
        @DisplayName("Nhóm bị khoá, thành viên thường vẫn thả được cảm xúc lên tin có sẵn")
        void reaction_whenRoomLocked_stillAllowed() throws Exception {
            // given — admin gửi một tin rồi khoá nhóm
            String messageId = sendAsAdmin("tin của trưởng nhóm");
            setFlag(settings -> settings.setAllowMemberSendMessage(false));

            // when / then
            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\":\"👍\"}"))
                    .andExpect(status().is2xxSuccessful());
        }

        // FR-013: "chuyển tiếp" nằm trong danh sách loại tin bị chặn.
        @Test
        @DisplayName("Nhóm bị khoá, thành viên thường chuyển tiếp tin vào nhóm → 403 và không tin nào lọt vào CSDL")
        void forward_whenRoomLocked_returns403AndPersistsNothing() throws Exception {
            // given — thành viên đọc được tin nguồn, nhưng nhóm đích đang khoá
            String sourceMessageId = sendAsAdmin("tin để chuyển tiếp");
            setFlag(settings -> settings.setAllowMemberSendMessage(false));
            int before = countMessages();

            // when / then
            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(forwardIntoRoom(sourceMessageId)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));

            assertThat(countMessages()).as("cả batch phải bị huỷ").isEqualTo(before);
        }

        @Test
        @DisplayName("Nhóm bị khoá, quản trị viên vẫn chuyển tiếp được vào nhóm → 200")
        void forward_whenRoomLocked_adminStillAllowed() throws Exception {
            String sourceMessageId = sendAsAdmin("tin để chuyển tiếp");
            setFlag(settings -> settings.setAllowMemberSendMessage(false));

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(forwardIntoRoom(sourceMessageId)))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Cờ tạo bình chọn")
    class CreatePollFlag {

        @Test
        @DisplayName("Tắt cờ, thành viên thường tạo bình chọn → 403 PERMISSION_DENIED")
        void createPoll_whenFlagOff_memberBlocked() throws Exception {
            setFlag(settings -> settings.setAllowMemberCreatePoll(false));

            mvc.perform(post("/api/polls")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(pollBody()))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));
        }

        @Test
        @DisplayName("Tắt cờ, quản trị viên vẫn tạo được bình chọn → 200")
        void createPoll_whenFlagOff_adminAllowed() throws Exception {
            setFlag(settings -> settings.setAllowMemberCreatePoll(false));

            mvc.perform(post("/api/polls")
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(pollBody()))
                    .andExpect(status().isOk());
        }

        // FR-015 — chỗ dễ làm hỏng nhất khi gom quyền: tắt quyền TẠO không được
        // tước khả năng người tạo đóng chính bình chọn của họ.
        @Test
        @DisplayName("Thành viên thường vẫn đóng được bình chọn DO CHÍNH HỌ tạo dù quyền tạo đã tắt")
        void closePoll_ownPoll_stillAllowedAfterFlagOff() throws Exception {
            // given — thành viên tạo bình chọn khi cờ còn bật
            var created = mvc.perform(post("/api/polls")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(pollBody()))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString();
            String pollId = json.readTree(created).path("poll").path("id").asText();
            setFlag(settings -> settings.setAllowMemberCreatePoll(false));

            // when / then
            mvc.perform(post("/api/polls/" + pollId + "/close")
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Cờ tạo ghi chú, nhắc hẹn")
    class CreateNoteFlag {

        @Test
        @DisplayName("Tắt cờ, thành viên thường tạo ghi chú → 403 PERMISSION_DENIED")
        void createNote_whenFlagOff_memberBlocked() throws Exception {
            setFlag(settings -> settings.setAllowMemberCreateNote(false));

            mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "conversationId", roomId,
                                    "content", "ghi chú thử"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));
        }

        @Test
        @DisplayName("Bật cờ, thành viên thường tạo ghi chú → 200")
        void createNote_whenFlagOn_memberAllowed() throws Exception {
            mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "conversationId", roomId,
                                    "content", "ghi chú thử"))))
                    .andExpect(status().isOk());
        }
    }

    @Nested
    @DisplayName("Cờ đổi tên & ảnh nhóm")
    class EditProfileFlag {

        // FR-002: mặc định TẮT để tái tạo đúng hành vi "chỉ quản trị viên" đang chạy.
        @Test
        @DisplayName("Mặc định, thành viên thường đổi tên nhóm → 403 PERMISSION_DENIED")
        void rename_byDefault_memberBlocked() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("name", "Tên mới"))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));
        }

        @Test
        @DisplayName("Trưởng nhóm nới quyền → thành viên thường đổi được tên nhóm")
        void rename_whenFlagOn_memberAllowed() throws Exception {
            setFlag(settings -> settings.setAllowMemberEditProfile(true));

            mvc.perform(put("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("name", "Tên mới"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.name").value("Tên mới"));
        }
    }

    @Nested
    @DisplayName("Cờ ghim nội dung")
    class PinFlag {

        @Test
        @DisplayName("Tắt cờ, thành viên thường ghim tin → 403 PERMISSION_DENIED")
        void pin_whenFlagOff_memberBlocked() throws Exception {
            String messageId = sendAsAdmin("tin để ghim");
            setFlag(settings -> settings.setAllowMemberPin(false));

            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("PERMISSION_DENIED"));
        }

        // FR-014: cờ chỉ chi phối hành động ghim MỚI, không dọn dẹp quá khứ.
        @Test
        @DisplayName("Nội dung đã ghim từ trước vẫn còn sau khi tắt cờ ghim")
        void pin_existingPinsSurviveFlagOff() throws Exception {
            String messageId = sendAsAdmin("tin đã ghim");
            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk());

            setFlag(settings -> settings.setAllowMemberPin(false));

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].message.id").value(messageId));
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helpers
    // ─────────────────────────────────────────────────────────────────────

    private void setFlag(java.util.function.Consumer<RoomSettingsEntity> mutation) {
        var settings = settingsRepo.findById(roomId).orElseGet(() -> new RoomSettingsEntity(roomId));
        mutation.accept(settings);
        settingsRepo.save(settings);
    }

    private String textMessage(String text) throws Exception {
        return json.writeValueAsString(Map.of("text", text));
    }

    private String pollBody() throws Exception {
        return json.writeValueAsString(Map.of(
                "conversationId", roomId,
                "question", "Ăn gì trưa nay?",
                "options", List.of("Cơm", "Phở")));
    }

    /**
     * Gửi tin bằng tài khoản quản trị viên và trả id tin.
     *
     * <p>Endpoint trả {@code Mono} nên phải {@code asyncDispatch} mới lấy được
     * body — bỏ bước này thì response rỗng và mọi thao tác sau trên id đó hỏng
     * theo một cách rất khó truy.
     */
    private String sendAsAdmin(String text) throws Exception {
        var async = mvc.perform(post("/api/rooms/" + roomId + "/messages")
                        .header("Authorization", "Bearer " + adminToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(textMessage(text)))
                .andReturn();
        var response = mvc.perform(asyncDispatch(async))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return json.readTree(response).path("id").asText();
    }

    private String forwardIntoRoom(String sourceMessageId) throws Exception {
        return json.writeValueAsString(Map.of(
                "messageIds", List.of(sourceMessageId),
                "recipientUserIds", List.of(),
                "recipientRoomIds", List.of(roomId),
                "clientBatchId", UUID.randomUUID().toString()));
    }

    private int countMessages() {
        return messageRepo.jdbcFindHistoryHead(roomId, admin.getId(), null, 100).size();
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private String saveRoom() {
        var id = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        var now = Instant.now();
        conversationRepo.save(new ConversationEntity(
                id, ConversationEntity.TYPE_ROOM, null, "Nhóm 029", admin.getId(), now));
        memberRepo.save(new ConversationMemberEntity(
                id, admin.getId(), ConversationMemberEntity.ROLE_ADMIN, now));
        memberRepo.save(new ConversationMemberEntity(
                id, member.getId(), ConversationMemberEntity.ROLE_MEMBER, now));
        settingsRepo.save(new RoomSettingsEntity(id));
        return id;
    }
}
