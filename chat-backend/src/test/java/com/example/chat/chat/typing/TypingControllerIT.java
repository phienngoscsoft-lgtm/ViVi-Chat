package com.example.chat.chat.typing;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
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
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 004 — Integration test cho luồng REST {@code POST /api/chat/dm/{peerId}/typing}.
 *
 * <p>Test verify:
 * <ul>
 *   <li>Happy: 204 + publish kênh đúng + payload đúng.</li>
 *   <li>Rate-limit drop trong cửa sổ 2s: cả 2 lần đều 204 nhưng chỉ publish 1.</li>
 *   <li>peerId == caller → 400 BAD_REQUEST.</li>
 *   <li>peerId không tồn tại → 404 NOT_FOUND.</li>
 *   <li>Thiếu Authorization → 401 UNAUTHENTICATED.</li>
 * </ul>
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class TypingControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private TypingRateLimiter rateLimiter;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        // FK order: messages → members → conversations → users.
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        // Reset rate-limiter giữa các test để không bị "rớt" oan.
        rateLimiter.cleanup(Instant.now().plusSeconds(120));

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashfortypingtest0000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("POST /api/chat/dm/{peerId}/typing — Happy path")
    class Happy {

        @Test
        @DisplayName("Caller hợp lệ → 204 và publish 2 lần: kênh typing:dm:<minId>_<maxId> + kênh system:<peerId>")
        void sendTyping_validCaller_returns204AndPublishesToBothChannels() throws Exception {
            // when
            mvc.perform(post("/api/chat/dm/" + bobId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // then — publish gọi đúng 2 lần với 2 channel khác nhau
            var channelCap = ArgumentCaptor.forClass(String.class);
            var payloadCap = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, times(2)).publish(channelCap.capture(), payloadCap.capture());

            var channels = channelCap.getAllValues();
            var payloads = payloadCap.getAllValues();
            String expectedDmKey = ChannelNames.dmKey(aliceId, bobId);

            assertThat(channels).containsExactlyInAnyOrder(
                    "typing:dm:" + expectedDmKey,
                    "system:" + bobId);

            // Payload kênh DM: TypingEventPayload (không có dmKey field)
            var dmPayload = payloads.stream()
                    .filter(p -> p instanceof TypingDtos.TypingEventPayload)
                    .map(p -> (TypingDtos.TypingEventPayload) p)
                    .findFirst()
                    .orElseThrow();
            assertThat(dmPayload.type()).isEqualTo("typing");
            assertThat(dmPayload.userId()).isEqualTo(aliceId);
            assertThat(dmPayload.ts()).isGreaterThan(0L);

            // Payload kênh system: SystemTypingEventPayload có thêm dmKey
            var sysPayload = payloads.stream()
                    .filter(p -> p instanceof TypingDtos.SystemTypingEventPayload)
                    .map(p -> (TypingDtos.SystemTypingEventPayload) p)
                    .findFirst()
                    .orElseThrow();
            assertThat(sysPayload.type()).isEqualTo("typing");
            assertThat(sysPayload.userId()).isEqualTo(aliceId);
            assertThat(sysPayload.dmKey()).isEqualTo(expectedDmKey);
            assertThat(sysPayload.ts()).isGreaterThan(0L);
        }
    }

    @Nested
    @DisplayName("Rate-limit — cửa sổ debounce 2s")
    class RateLimit {

        @Test
        @DisplayName("Gọi 2 lần liên tiếp < 2s → cả 2 trả 204 nhưng publish chỉ 1 cặp (typing:dm + system)")
        void sendTyping_twiceWithinWindow_publishesOnlyOnce() throws Exception {
            // FR-002 — quota 1 publish / 2s / (user, dmKey)
            mvc.perform(post("/api/chat/dm/" + bobId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());
            mvc.perform(post("/api/chat/dm/" + bobId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNoContent());

            // Mỗi event hợp lệ → 2 publish (typing:dm + system); lần 2 bị drop hoàn toàn
            verify(centrifugoClient, times(1))
                    .publish(eq("typing:dm:" + ChannelNames.dmKey(aliceId, bobId)), any());
            verify(centrifugoClient, times(1))
                    .publish(eq("system:" + bobId), any());
        }
    }

    @Nested
    @DisplayName("Validation lỗi")
    class ValidationErrors {

        @Test
        @DisplayName("peerId == caller → 400 BAD_REQUEST 'Cannot send typing to self'")
        void sendTyping_selfPeer_returns400() throws Exception {
            mvc.perform(post("/api/chat/dm/" + aliceId + "/typing")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("BAD_REQUEST"))
                    .andExpect(jsonPath("$.message").value("Cannot send typing to self"));
        }

        @Test
        @DisplayName("peerId không tồn tại → 404 NOT_FOUND")
        void sendTyping_unknownPeer_returns404() throws Exception {
            mvc.perform(post("/api/chat/dm/u_doesnotexist/typing")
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
            mvc.perform(post("/api/chat/dm/" + bobId + "/typing"))
                    .andExpect(status().isUnauthorized())
                    .andExpect(jsonPath("$.error").value("UNAUTHENTICATED"));
        }
    }
}
