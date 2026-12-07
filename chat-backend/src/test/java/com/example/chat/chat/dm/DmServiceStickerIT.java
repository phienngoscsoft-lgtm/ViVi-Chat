package com.example.chat.chat.dm;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.sticker.StickerEntity;
import com.example.chat.chat.sticker.StickerPackEntity;
import com.example.chat.chat.sticker.StickerPackRepository;
import com.example.chat.chat.sticker.StickerRepository;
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
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 011 — IT cho path "gửi sticker" qua endpoint hiện hữu
 * {@code POST /api/chat/dm/{peerId}/messages}. Bao phủ:
 * <ul>
 *   <li>Happy: gửi sticker → 200 + contentType=sticker + sticker field</li>
 *   <li>INVALID_STICKER khi stickerId không tồn tại</li>
 *   <li>INVALID_STICKER khi sticker thuộc pack disable (clarify Q3)</li>
 *   <li>CONFLICTING_FIELDS khi vừa có text vừa có stickerId</li>
 *   <li>EMPTY_MESSAGE khi tất cả null</li>
 * </ul>
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class DmServiceStickerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private StickerPackRepository packRepo;
    @Autowired private StickerRepository stickerRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String aliceToken;
    private String activeStickerId;
    private String disabledStickerId;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        stickerRepo.deleteAll();
        packRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        aliceId = alice.getId();
        bobId = bob.getId();
        aliceToken = jwt.issue(aliceId, "alice");

        var packActive = packRepo.save(new StickerPackEntity(
                "sp_a", "cuteness", "Cuteness",
                "http://cdn/cuteness/cover.png", 1, true, 1, Instant.now()));
        var packDisabled = packRepo.save(new StickerPackEntity(
                "sp_d", "old", "Old", "http://cdn/old/cover.png",
                2, false, 1, Instant.now()));
        var s1 = stickerRepo.save(new StickerEntity(
                "st_a1", packActive.getId(), 0,
                "http://cdn/cuteness/01.png", "image/png", 256, 256, Instant.now()));
        var sDis = stickerRepo.save(new StickerEntity(
                "st_d1", packDisabled.getId(), 0,
                "http://cdn/old/01.png", "image/png", 256, 256, Instant.now()));
        activeStickerId = s1.getId();
        disabledStickerId = sDis.getId();

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {

        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("Happy path")
    class Happy {

        @Test
        @DisplayName("Gửi sticker hợp lệ → 200 + payload có contentType=sticker + sticker field non-null")
        void sendStickerOk() throws Exception {
            var body = Map.of(
                    "stickerId", activeStickerId,
                    "clientMessageId", "cm-sticker-1");

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("sticker"))
                    .andExpect(jsonPath("$.text").doesNotExist())
                    .andExpect(jsonPath("$.sticker.id").value(activeStickerId))
                    .andExpect(jsonPath("$.sticker.url").value("http://cdn/cuteness/01.png"))
                    .andExpect(jsonPath("$.sticker.width").value(256))
                    .andExpect(jsonPath("$.sticker.height").value(256));

            // DB-level verify: tin lưu với content_type=sticker và sticker_id đúng.
            var saved = messageRepo.jdbcFindBySenderIdAndClientMessageId(aliceId, "cm-sticker-1");
            assertThat(saved).isPresent();
            assertThat(saved.get().getContentType()).isEqualTo("sticker");
            assertThat(saved.get().getStickerId()).isEqualTo(activeStickerId);
            assertThat(saved.get().getText()).isNull();
        }

        @Test
        @DisplayName("Idempotency: cùng clientMessageId gửi 2 lần → cùng 1 tin trong DB")
        void idempotencyOnSticker() throws Exception {
            var body = Map.of(
                    "stickerId", activeStickerId,
                    "clientMessageId", "cm-idem-1");

            for (int i = 0; i < 2; i++) {
                MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(body)))
                        .andExpect(request().asyncStarted())
                        .andReturn();
                mvc.perform(asyncDispatch(async)).andExpect(status().isOk());
            }

            // Đảm bảo chỉ 1 tin tồn tại
            long count = messageRepo.findAll().stream()
                    .filter(m -> "cm-idem-1".equals(m.getClientMessageId()))
                    .count();
            assertThat(count).isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("Validation errors")
    class Errors {

        @Test
        @DisplayName("stickerId không tồn tại → 400 INVALID_STICKER")
        void invalidStickerId() throws Exception {
            var body = Map.of(
                    "stickerId", "st_does_not_exist",
                    "clientMessageId", "cm-err-1");

            // Validation throw sync trước khi reach Mono → response sync, không asyncStarted.
            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_STICKER"));
        }

        @Test
        @DisplayName("Sticker thuộc pack disable → 400 INVALID_STICKER")
        void stickerInDisabledPack() throws Exception {
            var body = Map.of(
                    "stickerId", disabledStickerId,
                    "clientMessageId", "cm-err-2");

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_STICKER"));
        }

        @Test
        @DisplayName("Vừa text vừa stickerId → 400 CONFLICTING_FIELDS")
        void textAndStickerBothSet() throws Exception {
            var body = Map.of(
                    "text", "hi",
                    "stickerId", activeStickerId,
                    "clientMessageId", "cm-err-3");

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CONFLICTING_FIELDS"));
        }

        @Test
        @DisplayName("Không có text, attachment, sticker → 400 EMPTY_MESSAGE")
        void allEmpty() throws Exception {
            var body = Map.of("clientMessageId", "cm-err-4");

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("EMPTY_MESSAGE"));
        }
    }
}
