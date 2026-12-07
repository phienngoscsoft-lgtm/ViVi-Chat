package com.example.chat.chat.room;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageContentType;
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
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 014 US2 — IT cho quản lý thành viên + admin actions:
 * add/kick/role/update/delete/leave + auto-promote admin cuối.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomMemberManagementIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity alice; // admin
    private UserEntity bob;   // member
    private UserEntity carol; // member
    private UserEntity dave;  // non-member
    private String aliceToken;
    private String bobToken;
    private String daveToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        alice = saveUser("alice_us2", "Alice");
        bob   = saveUser("bob_us2", "Bob");
        carol = saveUser("carol_us2", "Carol");
        dave  = saveUser("dave_us2", "Dave");
        aliceToken = jwt.issue(alice.getId(), alice.getUsername());
        bobToken   = jwt.issue(bob.getId(), bob.getUsername());
        daveToken  = jwt.issue(dave.getId(), dave.getUsername());

        // Tạo room Alice (admin) + Bob + Carol
        var now = Instant.now();
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                ConversationEntity.TYPE_ROOM, null, "Test Room", alice.getId(), now);
        conversationRepo.save(room);
        roomId = room.getId();
        memberRepo.save(new ConversationMemberEntity(roomId, alice.getId(), "admin", now));
        memberRepo.save(new ConversationMemberEntity(roomId, bob.getId(), "member", now.plusSeconds(1)));
        memberRepo.save(new ConversationMemberEntity(roomId, carol.getId(), "member", now.plusSeconds(2)));
    }

    /** Nâng một thành viên lên phó nhóm trực tiếp trong DB (không qua API đang được test). */
    private void makeDeputy(UserEntity user) {
        var member = memberRepo.findById(new ConversationMemberEntity.Key(roomId, user.getId())).orElseThrow();
        member.setRole(ConversationMemberEntity.ROLE_ADMIN);
        memberRepo.save(member);
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/rooms/{id}/members — Add member")
    class AddMembers {

        @Test
        @DisplayName("Admin thêm 1 thành viên mới → 200 + member trong DB + 4 thành viên")
        void admin_addsNewMember() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of(dave.getId())));

            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(1))
                    .andExpect(jsonPath("$[0].userId").value(dave.getId()))
                    .andExpect(jsonPath("$[0].role").value("member"));

            assertThat(memberRepo.findByConversationId(roomId)).hasSize(4);
        }

        @Test
        @DisplayName("Thành viên thường thêm qua endpoint cũ khi phê duyệt bật → 200 mảng rỗng, người đó chưa vào nhóm")
        void member_addsViaLegacyEndpoint_whenApprovalOn_returnsEmptyArray() throws Exception {
            // FR-007 (037): thành viên thường được thêm người; endpoint cũ giữ
            // đúng hình dạng mảng cho bản app trước 037 (research.md QĐ-4).
            var body = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of(dave.getId())));

            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(0));

            assertThat(memberRepo.existsById(new ConversationMemberEntity.Key(roomId, dave.getId())))
                    .as("Dave phải nằm ở hàng chờ, chưa là thành viên")
                    .isFalse();
        }

        @Test
        @DisplayName("Người ngoài nhóm thêm thành viên → 403 NOT_A_MEMBER")
        void nonMember_cannotAdd_returns403() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of(bob.getId(), dave.getId())));

            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + daveToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        @Test
        @DisplayName("Thêm user đã trong nhóm → 400 MEMBER_ALREADY_EXISTS")
        void duplicateMember_returns400() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of(bob.getId())));

            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("MEMBER_ALREADY_EXISTS"));
        }

        @Test
        @DisplayName("Thêm user không tồn tại → 400 INVALID_MEMBER")
        void nonExistentUser_returns400() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of("u_khong_ton_tai")));

            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_MEMBER"));
        }

        @Test
        @DisplayName("Admin thêm thành viên → tin hệ thống lưu THAM CHIẾU người, không phải tên đã ghép")
        void admin_addsMember_createsSystemMessageWithUserReferences() throws Exception {
            // given — Alice (admin) thêm Dave
            var body = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of(dave.getId())));

            // when
            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk());

            // then — text lưu `<@userId>` để tên được dịch lại theo hồ sơ hiện tại
            // ở đường đọc; ghép tên vào đây là đóng băng tên cũ vĩnh viễn.
            assertThat(messageRepo.findHistoryHead(roomId, alice.getId(), 10))
                    .as("tin hệ thống báo thêm thành viên")
                    .anySatisfy(m -> {
                        assertThat(m.getContentType())
                                .isEqualTo(MessageContentType.SYSTEM);
                        assertThat(m.getText()).isEqualTo(
                                "<@" + alice.getId() + "> đã thêm <@" + dave.getId() + ">");
                        assertThat(m.getSenderId()).isEqualTo(alice.getId());
                    });
        }

        @Test
        @DisplayName("Người trong tin hệ thống đổi tên → tin CŨ hiển thị tên mới (không đóng băng tên cũ)")
        void systemMessage_showsCurrentName_afterMemberRenamed() throws Exception {
            // given — Alice thêm Dave, sinh ra tin hệ thống nhắc cả hai
            var addBody = json.writeValueAsString(
                    new RoomDtos.AddMembersRequest(List.of(dave.getId())));
            mvc.perform(post("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(addBody))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].text").value("Alice đã thêm Dave"));

            // when — Alice đổi tên hiển thị
            mvc.perform(put("/api/users/profile")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"displayName\":\"Alice Nguyễn\"}"))
                    .andExpect(status().isOk());

            // then — tin hệ thống đã tồn tại từ trước hiển thị theo tên mới
            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].text").value("Alice Nguyễn đã thêm Dave"));
        }
    }

    @Nested
    @DisplayName("DELETE /api/rooms/{id}/members/{userId} — Kick")
    class KickMember {

        @Test
        @DisplayName("Admin kick member → 204 + member bị xoá")
        void admin_kicks_returns204() throws Exception {
            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + bob.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            assertThat(memberRepo.findByConversationId(roomId))
                    .extracting(ConversationMemberEntity::getUserId)
                    .doesNotContain(bob.getId());
        }

        @Test
        @DisplayName("SEC-10: Kick → cắt người bị kick khỏi kênh tin nhắn và kênh typing của nhóm")
        void kick_unsubscribesKickedMemberFromRoomChannels() throws Exception {
            when(centrifugoClient.unsubscribe(any(), any())).thenReturn(Mono.just(Map.of()));

            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + bob.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            verify(centrifugoClient).unsubscribe(bob.getId(), "chat:room:" + roomId);
            verify(centrifugoClient).unsubscribe(bob.getId(), "typing:room:" + roomId);
        }

        @Test
        @DisplayName("Centrifugo lỗi khi cắt kênh → kick vẫn thành công (DB là nguồn sự thật)")
        void kick_succeeds_evenWhenUnsubscribeFails() throws Exception {
            when(centrifugoClient.unsubscribe(any(), any()))
                    .thenReturn(Mono.error(new IllegalStateException("centrifugo down")));

            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + bob.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
        }

        @Test
        @DisplayName("Admin kick chính mình → 400 SELF_KICK_FORBIDDEN")
        void selfKick_returns400() throws Exception {
            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + alice.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("SELF_KICK_FORBIDDEN"));
        }

        @Test
        @DisplayName("Non-admin kick → 403 NOT_AN_ADMIN")
        void member_cannotKick_returns403() throws Exception {
            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + carol.getId())
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_AN_ADMIN"));
        }

        @Test
        @DisplayName("SEC-09: Phó nhóm kick trưởng nhóm → 400 CANNOT_KICK_OWNER, trưởng nhóm vẫn trong nhóm")
        void deputy_cannotKickOwner_returns400() throws Exception {
            makeDeputy(bob);

            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + alice.getId())
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CANNOT_KICK_OWNER"));

            assertThat(memberRepo.existsById(new ConversationMemberEntity.Key(roomId, alice.getId())))
                    .as("trưởng nhóm phải còn trong nhóm").isTrue();
        }

        @Test
        @DisplayName("SEC-09: Phó nhóm kick phó nhóm khác → 403 ADMIN_CANNOT_KICK_ADMIN")
        void deputy_cannotKickOtherDeputy_returns403() throws Exception {
            makeDeputy(bob);
            makeDeputy(carol);

            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + carol.getId())
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ADMIN_CANNOT_KICK_ADMIN"));
        }

        @Test
        @DisplayName("Trưởng nhóm kick phó nhóm → 204")
        void owner_kicksDeputy_returns204() throws Exception {
            makeDeputy(bob);

            mvc.perform(delete("/api/rooms/" + roomId + "/members/" + bob.getId())
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
        }
    }

    @Nested
    @DisplayName("PUT /api/rooms/{id}/members/{userId}/role — Change role")
    class ChangeRole {

        @Test
        @DisplayName("Admin promote member → 200 + role=admin trong DB")
        void promoteToAdmin() throws Exception {
            var body = json.writeValueAsString(new RoomDtos.ChangeRoleRequest("admin"));

            mvc.perform(put("/api/rooms/" + roomId + "/members/" + bob.getId() + "/role")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.role").value("admin"));

            var bobMember = memberRepo.findById(
                    new ConversationMemberEntity.Key(roomId, bob.getId())).orElseThrow();
            assertThat(bobMember.isAdmin()).isTrue();
        }

        @Test
        @DisplayName("Trưởng nhóm tự hạ mình → 400 CANNOT_CHANGE_OWNER_ROLE (phải chuyển quyền trưởng nhóm)")
        void owner_cannotDemoteSelf_returns400() throws Exception {
            var body = json.writeValueAsString(new RoomDtos.ChangeRoleRequest("member"));

            mvc.perform(put("/api/rooms/" + roomId + "/members/" + alice.getId() + "/role")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CANNOT_CHANGE_OWNER_ROLE"));
        }

        @Test
        @DisplayName("SEC-09: Phó nhóm hạ trưởng nhóm → 400 CANNOT_CHANGE_OWNER_ROLE, trưởng nhóm vẫn là admin")
        void deputy_cannotDemoteOwner_returns400() throws Exception {
            makeDeputy(bob);
            var body = json.writeValueAsString(new RoomDtos.ChangeRoleRequest("member"));

            mvc.perform(put("/api/rooms/" + roomId + "/members/" + alice.getId() + "/role")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CANNOT_CHANGE_OWNER_ROLE"));

            assertThat(memberRepo.findById(new ConversationMemberEntity.Key(roomId, alice.getId()))
                    .orElseThrow().isAdmin()).as("trưởng nhóm vẫn giữ vai trò admin").isTrue();
        }

        @Test
        @DisplayName("SEC-09: Phó nhóm hạ phó nhóm khác → 403 ADMIN_CANNOT_CHANGE_ADMIN_ROLE")
        void deputy_cannotDemoteOtherDeputy_returns403() throws Exception {
            makeDeputy(bob);
            makeDeputy(carol);
            var body = json.writeValueAsString(new RoomDtos.ChangeRoleRequest("member"));

            mvc.perform(put("/api/rooms/" + roomId + "/members/" + carol.getId() + "/role")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("ADMIN_CANNOT_CHANGE_ADMIN_ROLE"));
        }

        @Test
        @DisplayName("Phó nhóm tự hạ mình xuống thành viên → 200")
        void deputy_demotesSelf_returns200() throws Exception {
            makeDeputy(bob);
            var body = json.writeValueAsString(new RoomDtos.ChangeRoleRequest("member"));

            mvc.perform(put("/api/rooms/" + roomId + "/members/" + bob.getId() + "/role")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.role").value("member"));
        }

        @Test
        @DisplayName("Role không hợp lệ → 400 INVALID_ROLE")
        void invalidRole_returns400() throws Exception {
            var body = json.writeValueAsString(new RoomDtos.ChangeRoleRequest("superadmin"));

            mvc.perform(put("/api/rooms/" + roomId + "/members/" + bob.getId() + "/role")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_ROLE"));
        }
    }

    @Nested
    @DisplayName("PUT /api/rooms/{id} — Update room")
    class UpdateRoom {

        @Test
        @DisplayName("Admin đổi tên → 200 + name mới trong DB")
        void admin_renamesRoom() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.UpdateRoomRequest("Nhóm mới"));

            mvc.perform(put("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.name").value("Nhóm mới"));
        }

        @Test
        @DisplayName("Member đổi tên → 403 NOT_AN_ADMIN")
        void member_cannotRename_returns403() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.UpdateRoomRequest("X"));

            mvc.perform(put("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Đổi tên rỗng → 400 INVALID_NAME")
        void emptyName_returns400() throws Exception {
            var body = json.writeValueAsString(
                    new RoomDtos.UpdateRoomRequest("   "));

            mvc.perform(put("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_NAME"));
        }
    }

    @Nested
    @DisplayName("DELETE /api/rooms/{id} — Giải tán nhóm + POST /leave")
    class DissolveAndLeave {

        @Test
        @DisplayName("Trưởng nhóm giải tán nhóm → 204 + deleted_at được đặt")
        void owner_dissolvesRoom() throws Exception {
            mvc.perform(delete("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            var room = conversationRepo.findById(roomId).orElseThrow();
            assertThat(room.getDeletedAt()).isNotNull();
        }

        @Test
        @DisplayName("Thành viên thường giải tán nhóm → 403 NOT_ROOM_OWNER")
        void member_cannotDissolve_returns403() throws Exception {
            mvc.perform(delete("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_ROOM_OWNER"));
        }

        @Test
        @DisplayName("Phó nhóm giải tán nhóm → 403 NOT_ROOM_OWNER (quản trị viên là chưa đủ)")
        void deputyAdmin_cannotDissolve_returns403() throws Exception {
            // given — Bob được nâng lên phó nhóm (role=admin) nhưng createdBy vẫn là Alice
            mvc.perform(put("/api/rooms/" + roomId + "/members/" + bob.getId() + "/role")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.ChangeRoleRequest("admin"))))
                    .andExpect(status().isOk());

            // when / then
            mvc.perform(delete("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_ROOM_OWNER"));

            assertThat(conversationRepo.findById(roomId).orElseThrow().getDeletedAt())
                    .as("nhóm vẫn còn sống sau khi phó nhóm bị từ chối")
                    .isNull();
        }

        @Test
        @DisplayName("Member tự rời nhóm → 204 + bị xoá khỏi members")
        void member_leavesRoom() throws Exception {
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            assertThat(memberRepo.findByConversationId(roomId))
                    .extracting(ConversationMemberEntity::getUserId)
                    .doesNotContain(bob.getId());
        }

        @Test
        @DisplayName("Non-member rời nhóm → 403 NOT_A_MEMBER")
        void nonMember_cannotLeave_returns403() throws Exception {
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + daveToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Owner (Trưởng nhóm) KHÔNG được rời trực tiếp → 400 OWNER_MUST_TRANSFER_FIRST")
        void ownerCannotLeaveDirectly_returns400() throws Exception {
            // Feature 014 Option A — Alice là owner (createdBy), phải transfer
            // quyền trước khi rời.
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("OWNER_MUST_TRANSFER_FIRST"));
        }

        @Test
        @DisplayName("Owner transfer xong rồi rời → 204 + Bob trở thành Trưởng nhóm")
        void ownerTransfersThenLeaves_works() throws Exception {
            // 1. Transfer ownership cho Bob
            mvc.perform(put("/api/rooms/" + roomId + "/transfer-ownership")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.TransferOwnershipRequest(bob.getId()))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.createdBy").value(bob.getId()))
                    .andExpect(jsonPath("$.myRole").value("admin")); // Alice vẫn admin

            // 2. Alice giờ không phải owner → rời được
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // 3. Verify: room còn 2 member, Bob là owner+admin, Carol vẫn member
            var room = conversationRepo.findById(roomId).orElseThrow();
            assertThat(room.getOwnerId()).isEqualTo(bob.getId());
            var members = memberRepo.findByConversationId(roomId);
            assertThat(members).hasSize(2);
            var bobMember = members.stream()
                    .filter(m -> m.getUserId().equals(bob.getId())).findFirst().orElseThrow();
            assertThat(bobMember.isAdmin()).isTrue();
        }

        @Test
        @DisplayName("Last non-owner rời (qua transfer chain) → owner cuối tự rời cũng block → phải dissolve")
        void chainLeaveUntilOwnerOnly() throws Exception {
            // Alice (owner) transfer cho Bob; Alice + Carol rời. Bob còn lại
            // mình → Bob là owner → leave blocked → bắt buộc dissolve.
            mvc.perform(put("/api/rooms/" + roomId + "/transfer-ownership")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.TransferOwnershipRequest(bob.getId()))))
                    .andExpect(status().isOk());
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
            var carolToken = jwt.issue(carol.getId(), carol.getUsername());
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isNoContent());

            // Bob giờ là owner duy nhất → /leave block.
            mvc.perform(post("/api/rooms/" + roomId + "/leave")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("OWNER_MUST_TRANSFER_FIRST"));

            // Bob phải dissolve room (delete).
            mvc.perform(delete("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNoContent());

            var room = conversationRepo.findById(roomId).orElseThrow();
            assertThat(room.getDeletedAt())
                    .as("Bob dissolve nhóm → soft-delete")
                    .isNotNull();
        }
    }

    @Nested
    @DisplayName("PUT /api/rooms/{id}/transfer-ownership — Feature 014 Option A")
    class TransferOwnership {

        @Test
        @DisplayName("Owner chuyển quyền cho thành viên → 200 + createdBy đổi + new owner role=admin")
        void ownerTransfers_succeeds() throws Exception {
            // Carol đang là member thường (role=member). Sau transfer phải
            // thành admin (đồng thời = owner).
            mvc.perform(put("/api/rooms/" + roomId + "/transfer-ownership")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.TransferOwnershipRequest(carol.getId()))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.createdBy").value(carol.getId()));

            var carolMember = memberRepo.findById(
                    new ConversationMemberEntity.Key(roomId, carol.getId()))
                    .orElseThrow();
            assertThat(carolMember.isAdmin())
                    .as("Carol auto-promote thành admin sau khi nhận ownership")
                    .isTrue();
        }

        @Test
        @DisplayName("Non-owner (phó nhóm) chuyển quyền → 403 NOT_OWNER")
        void nonOwnerTransfers_returns403() throws Exception {
            // Promote Bob thành admin trước
            var bobKey = new ConversationMemberEntity.Key(roomId, bob.getId());
            var bobMember = memberRepo.findById(bobKey).orElseThrow();
            bobMember.setRole("admin");
            memberRepo.save(bobMember);

            // Bob là admin (phó) nhưng không phải owner — không được transfer
            mvc.perform(put("/api/rooms/" + roomId + "/transfer-ownership")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.TransferOwnershipRequest(carol.getId()))))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_OWNER"));
        }

        @Test
        @DisplayName("Transfer cho chính mình → 400 INVALID_NEW_OWNER")
        void transferToSelf_returns400() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId + "/transfer-ownership")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.TransferOwnershipRequest(alice.getId()))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_NEW_OWNER"));
        }

        @Test
        @DisplayName("Transfer cho non-member → 400 INVALID_NEW_OWNER")
        void transferToNonMember_returns400() throws Exception {
            mvc.perform(put("/api/rooms/" + roomId + "/transfer-ownership")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(
                                    new RoomDtos.TransferOwnershipRequest(dave.getId()))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_NEW_OWNER"));
        }
    }
}
