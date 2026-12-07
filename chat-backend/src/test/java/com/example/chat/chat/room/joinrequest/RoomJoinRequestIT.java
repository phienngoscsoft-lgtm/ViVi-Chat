package com.example.chat.chat.room.joinrequest;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.room.RoomBlockedUserEntity;
import com.example.chat.chat.room.RoomBlockedUserRepository;
import com.example.chat.chat.room.settings.RoomSettingsEntity;
import com.example.chat.chat.room.settings.RoomSettingsRepository;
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
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 037 — Phê duyệt thành viên mới.
 * Tham chiếu: specs/037-room-join-approval/contracts/room-join-requests-api.yaml.
 *
 * <p>Sĩ số tối đa hạ xuống 5 để test "nhóm đầy" không phải tạo cả trăm user.
 * Nhóm mẫu có 3 thành viên: trưởng nhóm, phó nhóm, một thành viên thường.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@TestPropertySource(properties = "app.room.max-members=5")
class RoomJoinRequestIT {

    private static final int MAX_MEMBERS = 5;

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private RoomSettingsRepository settingsRepo;
    @Autowired private RoomBlockedUserRepository blockedUserRepo;
    @Autowired private RoomJoinRequestRepository joinRequestRepo;
    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity owner;
    private UserEntity deputy;
    private UserEntity member;
    private UserEntity newcomer;
    private UserEntity anotherNewcomer;
    private String ownerToken;
    private String deputyToken;
    private String memberToken;
    private String newcomerToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        // Con trước cha: bảng hàng chờ và cấu hình cascade theo conversations,
        // nhưng tin nhắn thì không.
        joinRequestRepo.deleteAll();
        blockedUserRepo.deleteAll();
        settingsRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        owner = saveUser("owner037", "Trưởng nhóm");
        deputy = saveUser("deputy037", "Phó nhóm");
        member = saveUser("member037", "Thành viên");
        newcomer = saveUser("newcomer037", "Người mới");
        anotherNewcomer = saveUser("another037", "Người mới 2");
        ownerToken = jwt.issue(owner.getId(), owner.getUsername());
        deputyToken = jwt.issue(deputy.getId(), deputy.getUsername());
        memberToken = jwt.issue(member.getId(), member.getUsername());
        newcomerToken = jwt.issue(newcomer.getId(), newcomer.getUsername());

        roomId = saveRoom();
    }

    @Nested
    @DisplayName("Thành viên thường thêm người khi phê duyệt BẬT")
    class MemberProposes {

        // FR-008: người được thêm vào hàng chờ, chưa là thành viên.
        @Test
        @DisplayName("Thêm một người → 200, người đó nằm trong pendingUserIds và chưa là thành viên")
        void shouldQueueNewcomer_whenMemberAddsWithApprovalOn() throws Exception {
            addMembers(memberToken, newcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.added.length()").value(0))
                    .andExpect(jsonPath("$.pendingUserIds[0]").value(newcomer.getId()))
                    .andExpect(jsonPath("$.skippedUserIds.length()").value(0));

            assertThat(isMember(newcomer)).isFalse();
            assertThat(pendingUserIds()).containsExactly(newcomer.getId());
        }

        // FR-011: người đang chờ không thấy nhóm.
        @Test
        @DisplayName("Người đang chờ mở nhóm → 403 NOT_A_MEMBER")
        void shouldHideRoom_fromPendingNewcomer() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            mvc.perform(get("/api/rooms/" + roomId).header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        // FR-016: mỗi người tối đa một yêu cầu, người đề xuất gốc giữ nguyên.
        @Test
        @DisplayName("Người khác đề xuất lại người đang chờ → vẫn một yêu cầu, giữ người đề xuất gốc")
        void shouldKeepOriginalRequest_whenProposedAgain() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            demoteToMember(deputy);

            addMembers(deputyToken, newcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pendingUserIds[0]").value(newcomer.getId()));

            var requests = joinRequestRepo.findByIdConversationIdOrderByRequestedAtAsc(roomId);
            assertThat(requests).hasSize(1);
            assertThat(requests.get(0).getRequestedBy()).isEqualTo(member.getId());
        }

        // FR-017: người bị chặn bị bỏ qua, không lộ lý do.
        @Test
        @DisplayName("Trong lô có người bị chặn → người đó vào skippedUserIds, người còn lại vẫn vào hàng chờ")
        void shouldSkipBlockedUser_withoutFailingBatch() throws Exception {
            blockedUserRepo.save(new RoomBlockedUserEntity(roomId, newcomer.getId(), owner.getId(), Instant.now()));

            addMembers(memberToken, newcomer, anotherNewcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.skippedUserIds[0]").value(newcomer.getId()))
                    .andExpect(jsonPath("$.pendingUserIds[0]").value(anotherNewcomer.getId()));

            assertThat(pendingUserIds()).containsExactly(anotherNewcomer.getId());
        }

        @Test
        @DisplayName("Mọi người được chọn đều bị chặn → 400 MEMBER_NOT_ADDABLE, không nêu lý do chặn")
        void shouldReturn400_whenOnlyBlockedUsersSelected() throws Exception {
            blockedUserRepo.save(new RoomBlockedUserEntity(roomId, newcomer.getId(), owner.getId(), Instant.now()));

            addMembers(memberToken, newcomer)
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("MEMBER_NOT_ADDABLE"));
        }

        // FR-020: không đề xuất được tài khoản đã khoá.
        @Test
        @DisplayName("Đề xuất tài khoản đã khoá → bị bỏ qua")
        void shouldSkipLockedAccount() throws Exception {
            lockAccount(newcomer);

            addMembers(memberToken, newcomer, anotherNewcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.skippedUserIds[0]").value(newcomer.getId()));
        }

        // FR-019: nhóm đầy thì không nhận đề xuất.
        @Test
        @DisplayName("Nhóm đã đủ sĩ số → 400 MEMBER_LIMIT_EXCEEDED")
        void shouldReturn400_whenRoomIsFull() throws Exception {
            fillRoomToLimit();

            addMembers(memberToken, newcomer)
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("MEMBER_LIMIT_EXCEEDED"));
        }
    }

    @Nested
    @DisplayName("Trưởng/phó nhóm thêm người")
    class AdminAdds {

        // FR-008a: quản trị viên thêm là vào thẳng.
        @Test
        @DisplayName("Phó nhóm thêm khi phê duyệt bật → vào thẳng, không qua hàng chờ")
        void shouldAdmitDirectly_whenDeputyAdds() throws Exception {
            addMembers(deputyToken, newcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.added[0].userId").value(newcomer.getId()))
                    .andExpect(jsonPath("$.pendingUserIds.length()").value(0));

            assertThat(isMember(newcomer)).isTrue();
            assertThat(pendingUserIds()).isEmpty();
        }

        @Test
        @DisplayName("Trưởng nhóm thêm thẳng người đang chờ → vào nhóm và hàng chờ tự sạch")
        void shouldClearPendingRequest_whenOwnerAddsPendingUserDirectly() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            addMembers(ownerToken, newcomer).andExpect(status().isOk());

            assertThat(isMember(newcomer)).isTrue();
            assertThat(pendingUserIds()).isEmpty();
        }
    }

    @Nested
    @DisplayName("POST /join-requests/{userId}/approve — Duyệt")
    class Approve {

        // FR-012: duyệt đi đúng đường thêm thẳng + tin hệ thống nêu đủ ba người.
        @Test
        @DisplayName("Trưởng nhóm duyệt → người được đề xuất thành thành viên thường + tin hệ thống nêu đủ ba người")
        void shouldAdmitNewcomer_whenOwnerApproves() throws Exception {
            // given
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            // when
            approve(ownerToken, newcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.userId").value(newcomer.getId()))
                    .andExpect(jsonPath("$.role").value("member"));

            // then
            assertThat(isMember(newcomer)).isTrue();
            assertThat(pendingUserIds()).isEmpty();
            assertThat(messageRepo.findHistoryHead(roomId, owner.getId(), 10))
                    .as("tin hệ thống lưu tham chiếu người duyệt, người được duyệt và người đề xuất")
                    .anySatisfy(message -> {
                        assertThat(message.getContentType()).isEqualTo(MessageContentType.SYSTEM);
                        assertThat(message.getText()).isEqualTo(
                                "<@" + owner.getId() + "> đã duyệt <@" + newcomer.getId()
                                        + "> vào nhóm theo đề xuất của <@" + member.getId() + ">");
                    });
        }

        // FR-021: mốc tham gia là lúc duyệt, không phải lúc đề xuất.
        @Test
        @DisplayName("Duyệt một yêu cầu cũ → thời điểm tham gia là lúc duyệt, không phải lúc đề xuất")
        void shouldSetJoinedAtToApprovalTime() throws Exception {
            // given — yêu cầu gửi từ 10 phút trước
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            var proposedAt = Instant.now().minus(10, ChronoUnit.MINUTES);
            jdbc.update("update room_join_requests set requested_at = ? where conversation_id = ?",
                    Timestamp.from(proposedAt), roomId);

            // when
            approve(ownerToken, newcomer).andExpect(status().isOk());

            // then
            var joinedAt = jdbc.queryForObject(
                    "select joined_at from conversation_members where conversation_id = ? and user_id = ?",
                    Timestamp.class, roomId, newcomer.getId()).toInstant();
            assertThat(joinedAt).isAfter(proposedAt.plus(9, ChronoUnit.MINUTES));
        }

        // FR-022: chỉ quản trị viên duyệt.
        @Test
        @DisplayName("Thành viên thường duyệt → 403 NOT_AN_ADMIN, yêu cầu còn nguyên")
        void shouldReturn403_whenMemberApproves() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            approve(memberToken, newcomer)
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_AN_ADMIN"));

            assertThat(pendingUserIds()).containsExactly(newcomer.getId());
        }

        // FR-019: nhóm đầy thì từ chối duyệt nhưng giữ yêu cầu.
        @Test
        @DisplayName("Nhóm đã đủ sĩ số lúc duyệt → 400 MEMBER_LIMIT_EXCEEDED, yêu cầu còn nguyên")
        void shouldKeepRequest_whenRoomBecameFullBeforeApproval() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            fillRoomToLimit();

            approve(ownerToken, newcomer)
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("MEMBER_LIMIT_EXCEEDED"));

            assertThat(pendingUserIds()).containsExactly(newcomer.getId());
        }

        // FR-020: tài khoản bị khoá trong lúc chờ thì không duyệt được.
        @Test
        @DisplayName("Tài khoản bị khoá trong lúc chờ → 400 ACCOUNT_INACTIVE")
        void shouldReturn400_whenAccountLockedWhileWaiting() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            lockAccount(newcomer);

            approve(ownerToken, newcomer)
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("ACCOUNT_INACTIVE"));
        }
    }

    @Nested
    @DisplayName("DELETE /join-requests/{userId} — Từ chối")
    class Reject {

        // FR-013: từ chối không để lại dấu vết trong hàng tin.
        @Test
        @DisplayName("Phó nhóm từ chối → 204, yêu cầu biến mất, không có tin hệ thống mới")
        void shouldDropRequestSilently_whenDeputyRejects() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            int messagesBefore = messageRepo.findHistoryHead(roomId, owner.getId(), 50).size();

            reject(deputyToken, newcomer).andExpect(status().isNoContent());

            assertThat(pendingUserIds()).isEmpty();
            assertThat(isMember(newcomer)).isFalse();
            assertThat(messageRepo.findHistoryHead(roomId, owner.getId(), 50)).hasSize(messagesBefore);
        }

        @Test
        @DisplayName("Thành viên thường từ chối → 403 NOT_AN_ADMIN")
        void shouldReturn403_whenMemberRejects() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            reject(memberToken, newcomer)
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_AN_ADMIN"));
        }
    }

    @Nested
    @DisplayName("GET /join-requests — Danh sách chờ")
    class ListRequests {

        // FR-010 + research QĐ-8: mọi thành viên đọc được, cũ nhất trước.
        @Test
        @DisplayName("Thành viên thường đọc danh sách → 200, cũ nhất trước, có tên người đề xuất")
        void shouldListOldestFirst_forAnyMember() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            addMembers(memberToken, anotherNewcomer).andExpect(status().isOk());
            jdbc.update("update room_join_requests set requested_at = ? where user_id = ?",
                    Timestamp.from(Instant.now().minus(1, ChronoUnit.HOURS)), anotherNewcomer.getId());

            var body = mvc.perform(get("/api/rooms/" + roomId + "/join-requests")
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(2))
                    .andExpect(jsonPath("$[0].userId").value(anotherNewcomer.getId()))
                    .andExpect(jsonPath("$[1].userId").value(newcomer.getId()))
                    .andExpect(jsonPath("$[1].requestedById").value(member.getId()))
                    .andExpect(jsonPath("$[1].accountActive").value(true))
                    .andReturn().getResponse().getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            assertThat(body).contains("Thành viên");
        }

        @Test
        @DisplayName("Người ngoài nhóm đọc → 403 NOT_A_MEMBER")
        void shouldReturn403_forOutsider() throws Exception {
            mvc.perform(get("/api/rooms/" + roomId + "/join-requests")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isForbidden());
        }
    }

    @Nested
    @DisplayName("Phê duyệt TẮT")
    class ApprovalOff {

        // FR-008: tắt phê duyệt thì thành viên thường thêm là vào thẳng.
        @Test
        @DisplayName("Thành viên thường thêm → vào thẳng, tin hệ thống ghi thành viên đó là người thêm")
        void shouldAdmitDirectly_whenApprovalOff() throws Exception {
            setApprovalRequired(false);

            addMembers(memberToken, newcomer)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.added[0].userId").value(newcomer.getId()));

            assertThat(isMember(newcomer)).isTrue();
            assertThat(messageRepo.findHistoryHead(roomId, owner.getId(), 10))
                    .anySatisfy(message -> assertThat(message.getText()).isEqualTo(
                            "<@" + member.getId() + "> đã thêm <@" + newcomer.getId() + ">"));
        }

        // FR-014: tắt công tắc không tự duyệt ai.
        @Test
        @DisplayName("Tắt phê duyệt khi còn yêu cầu → yêu cầu còn nguyên và vẫn duyệt được")
        void shouldKeepPendingRequests_whenApprovalTurnedOff() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            setApprovalRequired(false);

            assertThat(isMember(newcomer)).as("tắt công tắc không được đưa ai vào nhóm").isFalse();
            assertThat(pendingUserIds()).containsExactly(newcomer.getId());
            approve(ownerToken, newcomer).andExpect(status().isOk());
            assertThat(isMember(newcomer)).isTrue();
        }
    }

    @Nested
    @DisplayName("Xử lý trùng giữa các quản trị viên")
    class ConcurrentHandling {

        // FR-015, SC-005: mỗi yêu cầu chỉ một kết quả.
        @Test
        @DisplayName("Duyệt hai lần → lần hai 409 JOIN_REQUEST_ALREADY_HANDLED")
        void shouldReturn409_whenApprovedTwice() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            approve(ownerToken, newcomer).andExpect(status().isOk());

            approve(deputyToken, newcomer)
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("JOIN_REQUEST_ALREADY_HANDLED"));
        }

        @Test
        @DisplayName("Đã duyệt rồi người khác từ chối → 409, người đó vẫn là thành viên")
        void shouldKeepApproval_whenRejectedAfterwards() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            approve(ownerToken, newcomer).andExpect(status().isOk());

            reject(deputyToken, newcomer).andExpect(status().isConflict());

            assertThat(isMember(newcomer)).isTrue();
        }

        // FR-022: vai trò đọc tại lúc gọi.
        @Test
        @DisplayName("Phó nhóm vừa bị hạ xuống thành viên rồi bấm duyệt → 403")
        void shouldReturn403_whenDeputyDemotedBeforeApproving() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());
            demoteToMember(deputy);

            approve(deputyToken, newcomer).andExpect(status().isForbidden());
        }
    }

    @Nested
    @DisplayName("Chặn và giải tán")
    class BlockAndDissolve {

        // FR-018
        @Test
        @DisplayName("Chặn người đang chờ → yêu cầu của họ bị huỷ")
        void shouldCancelRequest_whenPendingUserBlocked() throws Exception {
            addMembers(memberToken, newcomer).andExpect(status().isOk());

            mvc.perform(post("/api/rooms/" + roomId + "/blocked-members")
                            .header("Authorization", "Bearer " + ownerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("userId", newcomer.getId()))))
                    .andExpect(status().isNoContent());

            assertThat(pendingUserIds()).isEmpty();
        }

        @Test
        @DisplayName("Giải tán nhóm → không còn yêu cầu nào của nhóm")
        void shouldPurgeRequests_whenRoomDissolved() throws Exception {
            addMembers(memberToken, newcomer, anotherNewcomer).andExpect(status().isOk());

            mvc.perform(delete("/api/rooms/" + roomId).header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isNoContent());

            assertThat(pendingUserIds()).isEmpty();
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helpers
    // ─────────────────────────────────────────────────────────────────────

    private ResultActions addMembers(String token, UserEntity... users) throws Exception {
        var ids = java.util.Arrays.stream(users).map(UserEntity::getId).toList();
        return mvc.perform(post("/api/rooms/" + roomId + "/member-additions")
                .header("Authorization", "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("memberIds", ids))));
    }

    private ResultActions approve(String token, UserEntity user) throws Exception {
        return mvc.perform(post("/api/rooms/" + roomId + "/join-requests/" + user.getId() + "/approve")
                .header("Authorization", "Bearer " + token));
    }

    private ResultActions reject(String token, UserEntity user) throws Exception {
        return mvc.perform(delete("/api/rooms/" + roomId + "/join-requests/" + user.getId())
                .header("Authorization", "Bearer " + token));
    }

    private void setApprovalRequired(boolean required) throws Exception {
        var body = json.writeValueAsString(Map.of(
                "allowMemberEditProfile", false,
                "allowMemberPin", true,
                "allowMemberCreateNote", true,
                "allowMemberCreatePoll", true,
                "allowMemberSendMessage", true,
                "highlightAdminMessages", true,
                "allowNewMemberReadHistory", true,
                "requireMemberApproval", required));
        mvc.perform(put("/api/rooms/" + roomId + "/settings")
                        .header("Authorization", "Bearer " + ownerToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk());
    }

    private List<String> pendingUserIds() {
        return joinRequestRepo.findByIdConversationIdOrderByRequestedAtAsc(roomId).stream()
                .map(RoomJoinRequestEntity::getUserId)
                .toList();
    }

    private boolean isMember(UserEntity user) {
        return memberRepo.existsById(new ConversationMemberEntity.Key(roomId, user.getId()));
    }

    private void demoteToMember(UserEntity user) {
        var membership = memberRepo.findById(new ConversationMemberEntity.Key(roomId, user.getId())).orElseThrow();
        membership.setRole(ConversationMemberEntity.ROLE_MEMBER);
        memberRepo.save(membership);
    }

    private void lockAccount(UserEntity user) {
        user.setDeactivatedAt(Instant.now());
        userJpa.save(user);
    }

    /** Thêm người lấp đầy nhóm tới {@link #MAX_MEMBERS} — yêu cầu chờ không chiếm chỗ. */
    private void fillRoomToLimit() {
        int current = memberRepo.findByConversationId(roomId).size();
        for (int i = current; i < MAX_MEMBERS; i++) {
            var filler = saveUser("filler037_" + i, "Lấp chỗ " + i);
            memberRepo.save(new ConversationMemberEntity(
                    roomId, filler.getId(), ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        }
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
                id, ConversationEntity.TYPE_ROOM, null, "Nhóm 037", owner.getId(), now));
        memberRepo.save(new ConversationMemberEntity(id, owner.getId(), ConversationMemberEntity.ROLE_ADMIN, now));
        memberRepo.save(new ConversationMemberEntity(id, deputy.getId(), ConversationMemberEntity.ROLE_ADMIN, now));
        memberRepo.save(new ConversationMemberEntity(id, member.getId(), ConversationMemberEntity.ROLE_MEMBER, now));
        settingsRepo.save(new RoomSettingsEntity(id));
        return id;
    }
}
