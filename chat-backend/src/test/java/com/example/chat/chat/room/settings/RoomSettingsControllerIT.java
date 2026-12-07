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
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 029 — IT cho hai endpoint cấu hình nhóm.
 * Tham chiếu: specs/029-room-permissions/contracts/room-settings-api.yaml.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomSettingsControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private RoomSettingsRepository settingsRepo;
    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity owner;
    private UserEntity member;
    private UserEntity outsider;
    private String ownerToken;
    private String memberToken;
    private String outsiderToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        settingsRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        owner = saveUser("owner029", "Trưởng nhóm");
        member = saveUser("member029", "Thành viên");
        outsider = saveUser("outsider029", "Người ngoài");
        ownerToken = jwt.issue(owner.getId(), owner.getUsername());
        memberToken = jwt.issue(member.getId(), member.getUsername());
        outsiderToken = jwt.issue(outsider.getId(), outsider.getUsername());

        roomId = saveRoom(owner, List.of(member));
    }

    @Nested
    @DisplayName("GET /api/rooms/{roomId}/settings")
    class ReadSettings {

        // FR-005: giao diện của thành viên thường phụ thuộc cấu hình nên họ phải đọc được.
        @Test
        @DisplayName("Thành viên thường đọc cấu hình → 200 + bộ giá trị hiện tại")
        void get_byOrdinaryMember_returns200() throws Exception {
            mvc.perform(get("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.allowMemberSendMessage").value(true));
        }

        // research.md QĐ-B: thiếu hàng nghĩa là "dùng mặc định", không phải lỗi.
        @Test
        @DisplayName("Nhóm chưa có hàng cấu hình → 200 với bộ mặc định, không phải lỗi")
        void get_whenSettingsRowMissing_returnsDefaults() throws Exception {
            // given — xoá hàng như thể backfill lỡ sót nhóm này
            settingsRepo.deleteById(roomId);

            // when / then
            mvc.perform(get("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.allowMemberEditProfile").value(false))
                    .andExpect(jsonPath("$.allowMemberPin").value(true))
                    .andExpect(jsonPath("$.allowNewMemberReadHistory").value(true));
        }

        @Test
        @DisplayName("Người ngoài nhóm đọc → 403 NOT_A_MEMBER")
        void get_byOutsider_returns403() throws Exception {
            mvc.perform(get("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + outsiderToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        // FR-004: DM không có cấu hình nào để đọc.
        @Test
        @DisplayName("Truyền id của cuộc trò chuyện 1-1 → 404")
        void get_withDmId_returns404() throws Exception {
            String dmId = saveDm(owner, member);

            mvc.perform(get("/api/rooms/" + dmId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("PUT /api/rooms/{roomId}/settings")
    class WriteSettings {

        @Test
        @DisplayName("Quản trị viên khoá nhóm → 200 + giá trị mới được lưu bền")
        void put_byAdmin_persistsNewValues() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(settingsJson(false)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.allowMemberSendMessage").value(false));

            assertThat(settingsRepo.findById(roomId).orElseThrow().isAllowMemberSendMessage())
                    .as("giá trị phải còn nguyên sau khi đóng mở lại màn hình")
                    .isFalse();
        }

        // FR-024a: chỉ hai cờ nặng nhất để lại dấu vết trong hàng tin.
        @Test
        @DisplayName("Khoá gửi tin → sinh một tin hệ thống trong hàng tin của nhóm")
        void put_lockRoom_createsSystemMessage() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(settingsJson(false)))
                    .andExpect(status().isOk());

            var systemTexts = messageRepo.jdbcFindHistoryHead(roomId, owner.getId(), null, 20)
                    .stream().map(m -> m.getText() == null ? "" : m.getText()).toList();
            assertThat(systemTexts).anyMatch(text -> text.contains("khoá"));
        }

        @Test
        @DisplayName("Đổi cấu hình nhưng không đụng hai cờ nặng → không sinh tin hệ thống nào")
        void put_lightFlagOnly_createsNoSystemMessage() throws Exception {
            int before = messageRepo.jdbcFindHistoryHead(roomId, owner.getId(), null, 50).size();

            var body = json.writeValueAsString(Map.of(
                    "allowMemberEditProfile", true,
                    "allowMemberPin", true,
                    "allowMemberCreateNote", true,
                    "allowMemberCreatePoll", true,
                    "allowMemberSendMessage", true,
                    "highlightAdminMessages", true,
                    "allowNewMemberReadHistory", true));
            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk());

            assertThat(messageRepo.jdbcFindHistoryHead(roomId, owner.getId(), null, 50))
                    .as("năm cờ còn lại đổi lặng lẽ, không rải tin vào cuộc trò chuyện")
                    .hasSize(before);
        }

        // FR-006: chỉ trưởng và phó nhóm được sửa.
        @Test
        @DisplayName("Thành viên thường sửa cấu hình → 403 NOT_AN_ADMIN")
        void put_byOrdinaryMember_returns403() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(settingsJson(false)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_AN_ADMIN"));
        }

        @Test
        @DisplayName("Thiếu một cờ trong body → 400 VALIDATION_FAILED")
        void put_missingFlag_returns400() throws Exception {
            var incomplete = json.writeValueAsString(Map.of("allowMemberPin", true));

            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(incomplete))
                    .andExpect(status().isBadRequest());
        }
    }

    @Nested
    @DisplayName("Cờ requireMemberApproval (037)")
    class MemberApprovalFlag {

        // FR-002: mặc định bật, không nhóm nào bị nới quyền âm thầm.
        @Test
        @DisplayName("Nhóm mới đọc cấu hình → requireMemberApproval = true")
        void shouldDefaultToApprovalRequired() throws Exception {
            mvc.perform(get("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.requireMemberApproval").value(true));
        }

        // FR-001 + FR-006: lưu bền và đổi lặng lẽ, không rải tin hệ thống.
        @Test
        @DisplayName("Quản trị viên tắt phê duyệt → lưu bền, không sinh tin hệ thống")
        void shouldPersistFlagSilently_whenAdminTurnsApprovalOff() throws Exception {
            int messagesBefore = messageRepo.jdbcFindHistoryHead(roomId, owner.getId(), null, 50).size();

            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(settingsJsonWithApproval(false)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.requireMemberApproval").value(false));

            assertThat(settingsRepo.findById(roomId).orElseThrow().isRequireMemberApproval()).isFalse();
            assertThat(messageRepo.jdbcFindHistoryHead(roomId, owner.getId(), null, 50))
                    .hasSize(messagesBefore);
        }

        // FR-005: bản app trước 037 gửi đủ 7 cờ, không biết cờ thứ 8.
        @Test
        @DisplayName("Bản app cũ lưu 7 cờ (thiếu khoá phê duyệt) → cờ phê duyệt giữ nguyên, không bị tắt")
        void shouldKeepApprovalFlag_whenLegacyClientOmitsIt() throws Exception {
            // given — quản trị viên đã tắt phê duyệt từ bản mới
            var settings = settingsRepo.findById(roomId).orElseThrow();
            settings.setRequireMemberApproval(false);
            settingsRepo.save(settings);

            // when — bản cũ gạt một cờ khác, body không có requireMemberApproval
            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(settingsJson(true)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.requireMemberApproval").value(false));

            // then
            assertThat(settingsRepo.findById(roomId).orElseThrow().isRequireMemberApproval())
                    .as("vắng mặt nghĩa là giữ nguyên, không phải false hay true")
                    .isFalse();
        }

        @Test
        @DisplayName("Thành viên thường tắt phê duyệt → 403 NOT_AN_ADMIN")
        void shouldReturn403_whenMemberChangesApprovalFlag() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId + "/settings")
                            .header("Authorization", "Bearer " + memberToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(settingsJsonWithApproval(false)))
                    .andExpect(status().isForbidden());

            assertThat(settingsRepo.findById(roomId).orElseThrow().isRequireMemberApproval()).isTrue();
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helpers
    // ─────────────────────────────────────────────────────────────────────

    private String settingsJson(boolean allowSendMessage) throws Exception {
        return json.writeValueAsString(Map.of(
                "allowMemberEditProfile", false,
                "allowMemberPin", true,
                "allowMemberCreateNote", true,
                "allowMemberCreatePoll", true,
                "allowMemberSendMessage", allowSendMessage,
                "highlightAdminMessages", true,
                "allowNewMemberReadHistory", true));
    }

    private String settingsJsonWithApproval(boolean requireApproval) throws Exception {
        return json.writeValueAsString(Map.of(
                "allowMemberEditProfile", false,
                "allowMemberPin", true,
                "allowMemberCreateNote", true,
                "allowMemberCreatePoll", true,
                "allowMemberSendMessage", true,
                "highlightAdminMessages", true,
                "allowNewMemberReadHistory", true,
                "requireMemberApproval", requireApproval));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private String saveRoom(UserEntity admin, List<UserEntity> members) {
        var id = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        var now = Instant.now();
        conversationRepo.save(new ConversationEntity(
                id, ConversationEntity.TYPE_ROOM, null, "Nhóm 029", admin.getId(), now));
        memberRepo.save(new ConversationMemberEntity(
                id, admin.getId(), ConversationMemberEntity.ROLE_ADMIN, now));
        for (var m : members) {
            memberRepo.save(new ConversationMemberEntity(
                    id, m.getId(), ConversationMemberEntity.ROLE_MEMBER, now));
        }
        settingsRepo.save(new RoomSettingsEntity(id));
        return id;
    }

    private String saveDm(UserEntity a, UserEntity b) {
        var id = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        var now = Instant.now();
        conversationRepo.save(new ConversationEntity(
                id, ConversationEntity.TYPE_DM,
                com.example.chat.chat.dm.ChannelNames.dmKey(a.getId(), b.getId()),
                null, a.getId(), now));
        memberRepo.save(new ConversationMemberEntity(
                id, a.getId(), ConversationMemberEntity.ROLE_MEMBER, now));
        memberRepo.save(new ConversationMemberEntity(
                id, b.getId(), ConversationMemberEntity.ROLE_MEMBER, now));
        return id;
    }
}
