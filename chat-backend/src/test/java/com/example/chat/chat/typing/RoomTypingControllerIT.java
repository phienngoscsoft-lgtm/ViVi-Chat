package com.example.chat.chat.typing;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 014 — Integration test cho {@code POST /api/rooms/{roomId}/typing}.
 *
 * <p>Test verify:
 * <ul>
 *   <li>Member gõ → 204 + publish đúng kênh {@code typing:room:{roomId}} với payload đúng.</li>
 *   <li>Rate-limit: 2 lần liên tiếp &lt; 2s → cả 2 trả 204 nhưng chỉ publish 1.</li>
 *   <li>Người không phải thành viên → 403 và KHÔNG publish.</li>
 *   <li>Room không tồn tại → 404.</li>
 *   <li>Thiếu Authorization → 401.</li>
 * </ul>
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomTypingControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private TypingRateLimiter rateLimiter;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId; // admin, member (caller)
    private String bobId;   // member (nhận fan-out system)
    private String daveId;  // non-member
    private String aliceToken;
    private String daveToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        // FK order: messages → members → conversations → users.
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        // Reset rate-limiter giữa các test để không bị "rớt" oan.
        rateLimiter.cleanup(Instant.now().plusSeconds(120));

        var alice = saveUser("aliceRT", "Alice");
        var bob = saveUser("bobRT", "Bob");
        var dave = saveUser("daveRT", "Dave");
        aliceId = alice.getId();
        bobId = bob.getId();
        daveId = dave.getId();
        aliceToken = jwt.issue(aliceId, "aliceRT");
        daveToken = jwt.issue(daveId, "daveRT");

        var now = Instant.now();
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                ConversationEntity.TYPE_ROOM, null, "Nhóm test typing", aliceId, now);
        conversationRepo.save(room);
        roomId = room.getId();
        memberRepo.save(new ConversationMemberEntity(roomId, aliceId,
                ConversationMemberEntity.ROLE_ADMIN, now));
        memberRepo.save(new ConversationMemberEntity(roomId, bob.getId(),
                ConversationMemberEntity.ROLE_MEMBER, now));

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashfortypingtest0000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/rooms/{roomId}/typing — Happy path")
    class Happy {

        @Test
        @DisplayName("Thành viên gõ → 204 + publish typing:room:<roomId> và fan-out system:<member> (trừ caller)")
        void sendTyping_member_returns204AndPublishesToRoomAndMemberSystemChannels() throws Exception {
            // Room có 2 thành viên: alice (caller) + bob → 1 publish room + 1 publish system:bob.
            // when
            mvc.perform(post("/api/rooms/" + roomId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // then — 2 publish tổng cộng, không có publish nào tới system của chính caller
            var channelCap = ArgumentCaptor.forClass(String.class);
            var payloadCap = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, times(2)).publish(channelCap.capture(), payloadCap.capture());

            assertThat(channelCap.getAllValues())
                    .containsExactlyInAnyOrder("typing:room:" + roomId, "system:" + bobId);
            assertThat(channelCap.getAllValues()).doesNotContain("system:" + aliceId);

            // Payload kênh typing:room — TypingEventPayload
            var roomPayload = payloadCap.getAllValues().stream()
                    .filter(p -> p instanceof TypingDtos.TypingEventPayload)
                    .map(p -> (TypingDtos.TypingEventPayload) p)
                    .findFirst().orElseThrow();
            assertThat(roomPayload.userId()).isEqualTo(aliceId);
            assertThat(roomPayload.ts()).isGreaterThan(0L);

            // Payload kênh system — SystemRoomTypingEventPayload mang conversationId=roomId
            var sysPayload = payloadCap.getAllValues().stream()
                    .filter(p -> p instanceof TypingDtos.SystemRoomTypingEventPayload)
                    .map(p -> (TypingDtos.SystemRoomTypingEventPayload) p)
                    .findFirst().orElseThrow();
            assertThat(sysPayload.type()).isEqualTo("typing");
            assertThat(sysPayload.userId()).isEqualTo(aliceId);
            assertThat(sysPayload.conversationId()).isEqualTo(roomId);
            assertThat(sysPayload.ts()).isGreaterThan(0L);
        }
    }

    @Nested
    @DisplayName("Rate-limit — cửa sổ debounce 2s")
    class RateLimit {

        @Test
        @DisplayName("Gọi 2 lần liên tiếp < 2s → cả 2 trả 204 nhưng publish chỉ 1 lần")
        void sendTyping_twiceWithinWindow_publishesOnlyOnce() throws Exception {
            mvc.perform(post("/api/rooms/" + roomId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
            mvc.perform(post("/api/rooms/" + roomId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            verify(centrifugoClient, times(1))
                    .publish(eq("typing:room:" + roomId), any());
        }
    }

    @Nested
    @DisplayName("Authorization")
    class Authorization {

        @Test
        @DisplayName("Người không phải thành viên → 403 NOT_A_MEMBER và KHÔNG publish")
        void sendTyping_nonMember_returns403AndNoPublish() throws Exception {
            mvc.perform(post("/api/rooms/" + roomId + "/typing")
                            .header("Authorization", "Bearer " + daveToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            verifyNoInteractions(centrifugoClient);
        }

        @Test
        @DisplayName("Room không tồn tại → 404 NOT_FOUND")
        void sendTyping_unknownRoom_returns404() throws Exception {
            mvc.perform(post("/api/rooms/c_doesnotexist000000/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }
    }

    @Nested
    @DisplayName("Authentication")
    class Auth {

        @Test
        @DisplayName("Thiếu Authorization header → 401 UNAUTHENTICATED")
        void sendTyping_missingToken_returns401() throws Exception {
            mvc.perform(post("/api/rooms/" + roomId + "/typing"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }
}
