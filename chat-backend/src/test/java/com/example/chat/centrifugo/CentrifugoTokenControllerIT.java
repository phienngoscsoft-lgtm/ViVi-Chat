package com.example.chat.centrifugo;

import com.example.chat.auth.AppJwtService;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

import java.time.Instant;
import java.util.UUID;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("CentrifugoTokenController Tích Hợp — Kênh realtime")
class CentrifugoTokenControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;

    private String aliceId;
    private String bobId;
    private String charlieId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var charlie = saveUser("charlie", "Charlie");

        aliceId = alice.getId();
        bobId = bob.getId();
        charlieId = charlie.getId();

        aliceToken = jwt.issue(aliceId, "alice");
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("GET /api/centrifugo/subscribe-token")
    class SubscribeToken {

        @Test
        @DisplayName("Thiếu token xác thực → Trả về 401")
        void missingAuthToken() throws Exception {
            mvc.perform(get("/api/centrifugo/subscribe-token")
                            .param("channel", "chat:dm:" + aliceId + "_" + bobId))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Thiếu tham số channel → Trả về 400")
        void missingChannelParam() throws Exception {
            mvc.perform(get("/api/centrifugo/subscribe-token")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isBadRequest());
        }

        @Nested
        @DisplayName("Phân quyền kênh DM (chat:dm:*)")
        class DmChannels {

            @Test
            @DisplayName("Đăng ký kênh DM thuộc về mình → Thành công")
            void authorizedDmChannel() throws Exception {
                String channel = "chat:dm:" + (aliceId.compareTo(bobId) <= 0 ? aliceId + "_" + bobId : bobId + "_" + aliceId);
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", channel))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.token").isString());
            }

            @Test
            @DisplayName("Đăng ký kênh DM của người khác → Bị từ chối 403")
            void unauthorizedDmChannel() throws Exception {
                String channel = "chat:dm:" + (bobId.compareTo(charlieId) <= 0 ? bobId + "_" + charlieId : charlieId + "_" + bobId);
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", channel))
                        .andExpect(status().isForbidden());
            }
        }

        @Nested
        @DisplayName("Phân quyền kênh Room (chat:room:*)")
        class RoomChannels {

            private String roomId;

            @BeforeEach
            void setUpRoom() {
                roomId = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
                conversationRepo.save(new ConversationEntity(roomId, ConversationEntity.TYPE_ROOM, null, "Test Room", aliceId, Instant.now()));
            }

            @Test
            @DisplayName("Đăng ký kênh Room mà mình là thành viên → Thành công")
            void authorizedRoomChannel() throws Exception {
                memberRepo.save(new ConversationMemberEntity(roomId, aliceId, ConversationMemberEntity.ROLE_MEMBER, Instant.now()));

                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", "chat:room:" + roomId))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.token").isString());
            }

            @Test
            @DisplayName("Đăng ký kênh Room mà mình KHÔNG phải là thành viên → Bị từ chối 403")
            void unauthorizedRoomChannel() throws Exception {
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", "chat:room:" + roomId))
                        .andExpect(status().isForbidden());
            }
        }

        @Nested
        @DisplayName("Phân quyền kênh System (system:*)")
        class SystemChannels {

            @Test
            @DisplayName("Đăng ký kênh System của chính mình → Thành công")
            void authorizedSystemChannel() throws Exception {
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", "system:" + aliceId))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.token").isString());
            }

            @Test
            @DisplayName("Đăng ký kênh System của người khác → Bị từ chối 403")
            void unauthorizedSystemChannel() throws Exception {
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", "system:" + bobId))
                        .andExpect(status().isForbidden());
            }
        }

        @Nested
        @DisplayName("Phân quyền kênh Kho cá nhân (chat:self:*)")
        class SelfChannels {

            // Feature 030 — backend publish lên chat:self:<userId> nhưng endpoint này
            // từng không có nhánh nào cho tiền tố đó: chính chủ cũng nhận 403 và client
            // thử lại vô hạn, kho cá nhân mất realtime.
            @Test
            @DisplayName("Đăng ký kênh kho cá nhân của chính mình → Thành công")
            void authorizedSelfChannel() throws Exception {
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", "chat:self:" + aliceId))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.token").isString());
            }

            @Test
            @DisplayName("Đăng ký kênh kho cá nhân của người khác → Bị từ chối 403")
            void unauthorizedSelfChannel() throws Exception {
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", "chat:self:" + bobId))
                        .andExpect(status().isForbidden());
            }
        }

        @Nested
        @DisplayName("Phân quyền kênh Typing (typing:dm:*)")
        class TypingChannels {

            @Test
            @DisplayName("Đăng ký kênh Typing của DM thuộc về mình → Thành công")
            void authorizedTypingChannel() throws Exception {
                String channel = "typing:dm:" + (aliceId.compareTo(bobId) <= 0 ? aliceId + "_" + bobId : bobId + "_" + aliceId);
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", channel))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.token").isString());
            }

            @Test
            @DisplayName("Đăng ký kênh Typing của DM người khác → Bị từ chối 403")
            void unauthorizedTypingChannel() throws Exception {
                String channel = "typing:dm:" + (bobId.compareTo(charlieId) <= 0 ? bobId + "_" + charlieId : charlieId + "_" + bobId);
                mvc.perform(get("/api/centrifugo/subscribe-token")
                                .header("Authorization", "Bearer " + aliceToken)
                                .param("channel", channel))
                        .andExpect(status().isForbidden());
            }
        }
    }
}
