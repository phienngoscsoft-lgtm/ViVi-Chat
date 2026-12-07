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
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomBlockIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private RoomBlockedUserRepository blockedUserRepo;
    @Autowired private MessageRepository messageRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity alice; // admin / owner
    private UserEntity bob;   // member
    private UserEntity carol; // member
    private String aliceToken;
    private String bobToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        messageRepo.deleteAll();
        blockedUserRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        alice = saveUser("alice_block", "Alice Admin");
        bob   = saveUser("bob_block", "Bob Member");
        carol = saveUser("carol_block", "Carol Member");

        aliceToken = jwt.issue(alice.getId(), alice.getUsername());
        bobToken   = jwt.issue(bob.getId(), bob.getUsername());

        var now = Instant.now();
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                ConversationEntity.TYPE_ROOM, null, "Room Block Test", alice.getId(), now);
        conversationRepo.save(room);
        roomId = room.getId();

        memberRepo.save(new ConversationMemberEntity(roomId, alice.getId(), "admin", now));
        memberRepo.save(new ConversationMemberEntity(roomId, bob.getId(), "member", now.plusSeconds(1)));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username, "pass", displayName, Instant.now()));
    }

    @Test
    @DisplayName("Admin có thể chặn thành viên và liệt kê danh sách bị chặn")
    void adminCanBlockAndListMember() throws Exception {
        // Admin chặn Bob
        mvc.perform(post("/api/rooms/" + roomId + "/blocked-members")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("userId", bob.getId()))))
                .andExpect(status().isNoContent());

        // Bob không còn trong danh sách thành viên
        assertThat(memberRepo.existsById(new ConversationMemberEntity.Key(roomId, bob.getId()))).isFalse();

        // Bob nằm trong danh sách bị chặn
        assertThat(blockedUserRepo.existsByIdConversationIdAndIdUserId(roomId, bob.getId())).isTrue();

        // Lấy danh sách bị chặn
        mvc.perform(get("/api/rooms/" + roomId + "/blocked-members")
                        .header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.length()").value(1))
                .andExpect(jsonPath("$[0].userId").value(bob.getId()))
                .andExpect(jsonPath("$[0].displayName").value("Bob Member"))
                .andExpect(jsonPath("$[0].blockedBy").value(alice.getId()));
    }

    @Test
    @DisplayName("Non-admin không thể thực hiện chặn hoặc lấy danh sách bị chặn")
    void nonAdminCannotBlockOrList() throws Exception {
        mvc.perform(post("/api/rooms/" + roomId + "/blocked-members")
                        .header("Authorization", "Bearer " + bobToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("userId", carol.getId()))))
                .andExpect(status().isForbidden());

        mvc.perform(get("/api/rooms/" + roomId + "/blocked-members")
                        .header("Authorization", "Bearer " + bobToken))
                .andExpect(status().isForbidden());
    }

    @Test
    @DisplayName("Admin có thể bỏ chặn người dùng khỏi nhóm")
    void adminCanUnblockMember() throws Exception {
        // Chặn Bob
        blockedUserRepo.save(new RoomBlockedUserEntity(roomId, bob.getId(), alice.getId(), Instant.now()));

        // Admin bỏ chặn Bob
        mvc.perform(delete("/api/rooms/" + roomId + "/blocked-members/" + bob.getId())
                        .header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isNoContent());

        assertThat(blockedUserRepo.existsByIdConversationIdAndIdUserId(roomId, bob.getId())).isFalse();
    }

    @Test
    @DisplayName("Admin thêm người dùng đang ở danh sách bị chặn -> Tự động bỏ chặn")
    void adminAddingBlockedMember_autoUnblocks() throws Exception {
        blockedUserRepo.save(new RoomBlockedUserEntity(roomId, carol.getId(), alice.getId(), Instant.now()));

        // Admin thêm Carol vào nhóm
        mvc.perform(post("/api/rooms/" + roomId + "/members")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("memberIds", List.of(carol.getId())))))
                .andExpect(status().isOk());

        // Carol đã vào nhóm và không còn ở danh sách chặn
        assertThat(memberRepo.existsById(new ConversationMemberEntity.Key(roomId, carol.getId()))).isTrue();
        assertThat(blockedUserRepo.existsByIdConversationIdAndIdUserId(roomId, carol.getId())).isFalse();
    }
}
