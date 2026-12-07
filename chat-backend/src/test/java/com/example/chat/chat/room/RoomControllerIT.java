package com.example.chat.chat.room;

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
import org.springframework.test.web.servlet.MvcResult;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 014 — IT cho RoomController.
 * Phủ POST /api/rooms (tạo nhóm) + GET /api/rooms/{id} + GET members.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    /** Mock Centrifugo để chặn HTTP call ra ngoài + check publish event. */
    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity alice;
    private UserEntity bob;
    private UserEntity carol;
    private UserEntity dave;
    private String aliceToken;
    private String daveToken;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        alice = saveUser("alice014", "Alice");
        bob   = saveUser("bob014", "Bob");
        carol = saveUser("carol014", "Carol");
        dave  = saveUser("dave014", "Dave");
        aliceToken = jwt.issue(alice.getId(), alice.getUsername());
        daveToken  = jwt.issue(dave.getId(),  dave.getUsername());
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/rooms — tạo nhóm")
    class CreateRoom {

        @Test
        @DisplayName("Tạo nhóm 3 thành viên với name → 200 + creator ADMIN + others MEMBER")
        void createRoom_threeMembers_returnsRoomDtoWithCreatorAsAdmin() throws Exception {
            // FR-001, FR-003: creator + 2 others, creator role=admin
            var body = json.writeValueAsString(new RoomDtos.CreateRoomRequest(
                    "Nhóm thử nghiệm",
                    List.of(bob.getId(), carol.getId()),
                    null));

            MvcResult result = mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").isString())
                    .andExpect(jsonPath("$.name").value("Nhóm thử nghiệm"))
                    .andExpect(jsonPath("$.memberCount").value(3))
                    .andExpect(jsonPath("$.createdBy").value(alice.getId()))
                    .andExpect(jsonPath("$.myRole").value("admin"))
                    .andReturn();

            String roomId = json.readTree(result.getResponse().getContentAsString()).get("id").asText();
            // Verify member rows: alice admin, bob+carol member
            var members = memberRepo.findByConversationId(roomId);
            assertThat(members).hasSize(3);
            var aliceMember = members.stream()
                    .filter(m -> m.getUserId().equals(alice.getId())).findFirst().orElseThrow();
            assertThat(aliceMember.getRole()).isEqualTo("admin");
            var bobMember = members.stream()
                    .filter(m -> m.getUserId().equals(bob.getId())).findFirst().orElseThrow();
            assertThat(bobMember.getRole()).isEqualTo("member");
        }

        @Test
        @DisplayName("Tạo nhóm name rỗng → name tự sinh từ tên 3 thành viên đầu")
        void createRoom_emptyName_autoGeneratesFromDisplayNames() throws Exception {
            // FR-002: name optional, auto-generate
            var body = json.writeValueAsString(new RoomDtos.CreateRoomRequest(
                    null, List.of(bob.getId(), carol.getId()), null));

            mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.name").value("Alice, Bob, Carol"));
        }

        @Test
        @DisplayName("memberIds chỉ có 1 (tổng 2 < 3) → 400 INVALID_MEMBER_COUNT")
        void createRoom_tooFewMembers_returns400() throws Exception {
            // FR-001: cần tối thiểu 3 thành viên
            var body = json.writeValueAsString(new RoomDtos.CreateRoomRequest(
                    "Nhóm thiếu", List.of(bob.getId()), null));

            // Bean validation @Size(min=2) trên memberIds chặn ngay → 400
            mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest());
        }

        @Test
        @DisplayName("memberIds chứa id không tồn tại → 400 INVALID_MEMBER")
        void createRoom_invalidMemberId_returns400() throws Exception {
            var body = json.writeValueAsString(new RoomDtos.CreateRoomRequest(
                    "Nhóm sai", List.of(bob.getId(), "u_doesnotexist"), null));

            mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_MEMBER"));
        }

        @Test
        @DisplayName("Idempotent: cùng clientRoomId → trả về room đã tạo")
        void createRoom_idempotentClientRoomId_returnsSameRoom() throws Exception {
            // FR-004: idempotency theo clientRoomId + creator
            String clientId = UUID.randomUUID().toString();
            var body = json.writeValueAsString(new RoomDtos.CreateRoomRequest(
                    "Idempotent", List.of(bob.getId(), carol.getId()), clientId));

            var r1 = mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andReturn();
            var r2 = mvc.perform(post("/api/rooms")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(body))
                    .andExpect(status().isOk())
                    .andReturn();

            String id1 = json.readTree(r1.getResponse().getContentAsString()).get("id").asText();
            String id2 = json.readTree(r2.getResponse().getContentAsString()).get("id").asText();
            assertThat(id2).as("idempotent → cùng id room").isEqualTo(id1);
            assertThat(conversationRepo.count()).as("không tạo room thứ 2").isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("GET /api/rooms/{id} — info nhóm")
    class GetRoom {

        @Test
        @DisplayName("Member xem info nhóm → 200 + myRole đúng")
        void getRoom_asMember_returnsRoomDto() throws Exception {
            // FR-019, FR-023
            String roomId = createSampleRoom();

            mvc.perform(get("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value(roomId))
                    .andExpect(jsonPath("$.myRole").value("admin"))
                    .andExpect(jsonPath("$.memberCount").value(3));
        }

        @Test
        @DisplayName("Non-member xem info → 403 NOT_A_MEMBER")
        void getRoom_asNonMember_returns403() throws Exception {
            // FR-023: verify membership
            String roomId = createSampleRoom();

            mvc.perform(get("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + daveToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        @Test
        @DisplayName("Room không tồn tại → 404")
        void getRoom_notFound_returns404() throws Exception {
            mvc.perform(get("/api/rooms/c_doesnotexist")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Room đã soft-delete → 404")
        void getRoom_softDeleted_returns404() throws Exception {
            String roomId = createSampleRoom();
            var room = conversationRepo.findById(roomId).orElseThrow();
            room.setDeletedAt(Instant.now());
            conversationRepo.save(room);

            mvc.perform(get("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("GET /api/rooms/{id}/members — danh sách thành viên")
    class ListMembers {

        @Test
        @DisplayName("Member list members → trả 3 row + admin sort lên đầu")
        void listMembers_returnsThreeWithAdminFirst() throws Exception {
            // FR-019
            String roomId = createSampleRoom();

            mvc.perform(get("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.length()").value(3))
                    .andExpect(jsonPath("$[0].role").value("admin"))
                    .andExpect(jsonPath("$[0].userId").value(alice.getId()));
        }

        @Test
        @DisplayName("Non-member list → 403")
        void listMembers_asNonMember_returns403() throws Exception {
            String roomId = createSampleRoom();

            mvc.perform(get("/api/rooms/" + roomId + "/members")
                            .header("Authorization", "Bearer " + daveToken))
                    .andExpect(status().isForbidden());
        }
    }

    // ===== Helpers =====

    /** Tạo nhanh 1 room Alice/Bob/Carol cho các test khác. */
    private String createSampleRoom() throws Exception {
        var body = json.writeValueAsString(new RoomDtos.CreateRoomRequest(
                "Sample", List.of(bob.getId(), carol.getId()), null));
        var result = mvc.perform(post("/api/rooms")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(result.getResponse().getContentAsString()).get("id").asText();
    }
}
