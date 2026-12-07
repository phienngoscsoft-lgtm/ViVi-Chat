package com.example.chat.chat.reaction;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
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

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;
import reactor.core.publisher.Mono;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class ReactionControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageReactionRepository reactionRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String mallotyId;
    private String aliceToken;
    private String mallotyToken;
    private String messageId;
    private String dmChannel;

    @BeforeEach
    void setUp() {
        reactionRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var mallory = saveUser("mallory", "Mallory");
        aliceId = alice.getId();
        bobId = bob.getId();
        mallotyId = mallory.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        mallotyToken = jwt.issue(mallotyId, "mallory");

        // Seed một DM Alice↔Bob với 1 message do Alice gửi.
        var dmKey = ChannelNames.dmKey(aliceId, bobId);
        var conv = conversationRepo.save(new ConversationEntity(
                "c_" + shortId(), "dm", dmKey, null, aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), bobId, "member", Instant.now()));
        var msg = messageRepo.save(new MessageEntity(
                "m_" + shortId(), conv.getId(), aliceId, null, "text", "hello bob", Instant.now()));
        messageId = msg.getId();
        dmChannel = ChannelNames.dm(aliceId, bobId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("PUT /api/chat/messages/{id}/reactions/me — Set reaction")
    class SetReaction {

        @Test
        @DisplayName("User là member → đặt emoji thành công, ghi DB + publish realtime đúng channel")
        void setEmoji_asMember_persistsAndPublishes() throws Exception {
            // when
            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("emoji", "❤️"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messageId").value(messageId))
                    .andExpect(jsonPath("$.reactions.length()").value(1))
                    .andExpect(jsonPath("$.reactions[0].userId").value(aliceId))
                    .andExpect(jsonPath("$.reactions[0].emoji").value("❤️"));

            // then — persisted
            var key = new MessageReactionEntity.Key(messageId, aliceId);
            assertThat(reactionRepo.findById(key)).isPresent();
            assertThat(reactionRepo.findById(key).get().getEmoji()).isEqualTo("❤️");

            // then — published (RT-01: realtime đi qua outbox → publish bất đồng
            // bộ sau AFTER_COMMIT, dùng timeout để chờ thay vì verify tức thì).
            ArgumentCaptor<Object> payload = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, timeout(2000)).publish(eq(dmChannel), payload.capture());
            var node = json.valueToTree(payload.getValue());
            assertThat(node.get("type").asText()).isEqualTo("reaction");
            assertThat(node.get("messageId").asText()).isEqualTo(messageId);
            assertThat(node.get("userId").asText()).isEqualTo(aliceId);
            assertThat(node.get("emoji").asText()).isEqualTo("❤️");
        }

        @Test
        @DisplayName("Đặt emoji 2 lần khác nhau → row được update tại chỗ (vẫn 1 reaction của user)")
        void setEmoji_twice_updatesInPlace() throws Exception {
            setMyReaction(aliceToken, "👍");
            setMyReaction(aliceToken, "😂");

            assertThat(reactionRepo.count()).isEqualTo(1);
            var stored = reactionRepo.findById(new MessageReactionEntity.Key(messageId, aliceId));
            assertThat(stored).isPresent();
            assertThat(stored.get().getEmoji()).isEqualTo("😂");
        }

        @Test
        @DisplayName("Body {emoji:null} → xoá reaction của user, snapshot trống")
        void nullEmoji_removesReaction() throws Exception {
            setMyReaction(aliceToken, "❤️");
            assertThat(reactionRepo.count()).isEqualTo(1);

            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\":null}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.reactions.length()").value(0));

            assertThat(reactionRepo.count()).isZero();
        }

        @Test
        @DisplayName("Phản ứng từ 2 user khác nhau cùng tồn tại độc lập")
        void twoUsersReactIndependently() throws Exception {
            // Mallory chưa là member — đẩy Mallory vào conversation cho test này
            var convId = conversationRepo.findByDmKey(ChannelNames.dmKey(aliceId, bobId))
                    .orElseThrow().getId();
            memberRepo.save(new ConversationMemberEntity(convId, mallotyId, "member", Instant.now()));

            setMyReaction(aliceToken, "❤️");
            setMyReaction(mallotyToken, "👍");

            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\":\"❤️\"}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.reactions.length()").value(2));
        }

        @Test
        @DisplayName("Đặt emoji trong Room/Group chat thành công")
        void setEmoji_inRoom_success() throws Exception {
            // Seed a room conversation and member
            var roomConv = conversationRepo.save(new ConversationEntity(
                    "c_" + shortId(), "room", null, "My Group", aliceId, Instant.now()));
            memberRepo.save(new ConversationMemberEntity(roomConv.getId(), aliceId, "member", Instant.now()));
            memberRepo.save(new ConversationMemberEntity(roomConv.getId(), bobId, "member", Instant.now()));

            var roomMsg = messageRepo.save(new MessageEntity(
                    "m_" + shortId(), roomConv.getId(), bobId, null, "text", "hello room", Instant.now()));

            // PUT reaction
            mvc.perform(put("/api/chat/messages/" + roomMsg.getId() + "/reactions/me")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("emoji", "😆"))))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messageId").value(roomMsg.getId()))
                    .andExpect(jsonPath("$.reactions.length()").value(1))
                    .andExpect(jsonPath("$.reactions[0].userId").value(aliceId))
                    .andExpect(jsonPath("$.reactions[0].emoji").value("😆"));

            // Verify Centrifugo publication to correct room channel
            String roomChannel = ChannelNames.room(roomConv.getId());
            ArgumentCaptor<Object> payload = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, timeout(2000)).publish(eq(roomChannel), payload.capture());
            var node = json.valueToTree(payload.getValue());
            assertThat(node.get("type").asText()).isEqualTo("reaction");
            assertThat(node.get("messageId").asText()).isEqualTo(roomMsg.getId());
            assertThat(node.get("userId").asText()).isEqualTo(aliceId);
            assertThat(node.get("emoji").asText()).isEqualTo("😆");
        }
    }

    @Nested
    @DisplayName("Auth & quyền")
    class AuthAndPermissions {

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void missingToken_returns401() throws Exception {
            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\":\"❤️\"}"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("User không phải member của conversation → 404 NOT_FOUND (không lộ thông tin)")
        void nonMember_returns404() throws Exception {
            // Mallory không thuộc DM Alice↔Bob
            mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                            .header("Authorization", "Bearer " + mallotyToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\":\"❤️\"}"))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));

            assertThat(reactionRepo.count()).isZero();
        }

        @Test
        @DisplayName("messageId không tồn tại → 404 NOT_FOUND")
        void unknownMessage_returns404() throws Exception {
            mvc.perform(put("/api/chat/messages/m_doesnotexist/reactions/me")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"emoji\":\"❤️\"}"))
                    .andExpect(status().isNotFound());
        }
    }

    private void setMyReaction(String token, String emoji) throws Exception {
        mvc.perform(put("/api/chat/messages/" + messageId + "/reactions/me")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of("emoji", emoji))))
                .andExpect(status().isOk());
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + shortId();
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private static String shortId() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }
}
