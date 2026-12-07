package com.example.chat.chat.sticker.personal;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.forward.MessageForwardBatchRepository;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.sticker.StickerRepository;
import com.example.chat.common.TestImages;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.awt.Color;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 039 — Luật gửi sticker cá nhân qua các endpoint gửi tin có sẵn (FR-029/030/031):
 * chủ gửi được ở 1:1 và nhóm; người khác không gửi mới được nhưng chuyển tiếp được.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Gửi sticker cá nhân qua tin nhắn")
class PersonalStickerSendIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private StickerRepository stickerRepo;

    @MockBean private StorageClient storage;
    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String aliceToken;
    private String bobToken;
    private String aliceStickerId;

    @BeforeEach
    void setUp() throws Exception {
        cleanDatabase();
        aliceId = saveUser("alice").getId();
        bobId = saveUser("bob").getId();
        carolId = saveUser("carol").getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");
        saveDmConversation(aliceId, bobId);

        when(storage.upload(anyString(), any(byte[].class), anyString()))
                .thenAnswer(invocation -> "http://localhost:9000/chat-attachments/" + invocation.getArgument(0));
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        String created = mvc.perform(multipart("/api/stickers/mine")
                        .file(new MockMultipartFile("file", "s.jpg", "image/jpeg",
                                TestImages.solid(600, 600, Color.ORANGE, "jpg")))
                        .header("Authorization", "Bearer " + aliceToken))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        aliceStickerId = json.readTree(created).get("sticker").get("id").asText();
    }

    @AfterEach
    void tearDown() {
        cleanDatabase();
    }

    @Test
    @DisplayName("Alice gửi sticker cá nhân của mình qua 1:1 → 200, payload sticker.personal=true, đánh dấu đã từng gửi")
    void shouldSendPersonalSticker_whenOwnerSendsInDm() throws Exception {
        // FR-029, FR-031
        sendDm(aliceToken, bobId, aliceStickerId, "cm-ps-dm-1")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.contentType").value("sticker"))
                .andExpect(jsonPath("$.sticker.id").value(aliceStickerId))
                .andExpect(jsonPath("$.sticker.personal").value(true));

        assertThat(stickerRepo.findById(aliceStickerId)).get()
                .satisfies(sticker -> assertThat(sticker.getFirstSentAt()).isNotNull());
    }

    @Test
    @DisplayName("Alice gửi sticker cá nhân vào nhóm → 200")
    void shouldSendPersonalSticker_whenOwnerSendsInRoom() throws Exception {
        // FR-029: nhóm cũng như 1:1
        var room = saveRoom(aliceId, bobId);

        MvcResult async = mvc.perform(post("/api/rooms/" + room.getId() + "/messages")
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "stickerId", aliceStickerId, "clientMessageId", "cm-ps-room-1"))))
                .andExpect(request().asyncStarted())
                .andReturn();
        mvc.perform(asyncDispatch(async))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.sticker.personal").value(true));
    }

    @Test
    @DisplayName("Bob gửi sticker cá nhân của Alice như tin mới → 403 PERSONAL_STICKER_NOT_OWNED")
    void shouldReject_whenNonOwnerSendsPersonalSticker() throws Exception {
        // FR-030, SC-010
        mvc.perform(post("/api/chat/dm/" + aliceId + "/messages")
                        .header("Authorization", "Bearer " + bobToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "stickerId", aliceStickerId, "clientMessageId", "cm-ps-steal-1"))))
                .andExpect(status().isForbidden())
                .andExpect(jsonPath("$.error").value("PERSONAL_STICKER_NOT_OWNED"));
    }

    @Test
    @DisplayName("Bob CHUYỂN TIẾP tin sticker cá nhân của Alice cho Carol → 200, tin mới giữ đúng sticker")
    void shouldAllowForward_whenNonOwnerForwardsExistingMessage() throws Exception {
        // FR-030, SC-010: chuyển tiếp tin có sẵn vẫn được
        sendDm(aliceToken, bobId, aliceStickerId, "cm-ps-fwd-src").andExpect(status().isOk());
        String sourceId = messageRepo.jdbcFindBySenderIdAndClientMessageId(aliceId, "cm-ps-fwd-src")
                .orElseThrow().getId();

        String response = mvc.perform(post("/api/chat/messages/forward")
                        .header("Authorization", "Bearer " + bobToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "messageIds", List.of(sourceId),
                                "recipientUserIds", List.of(carolId),
                                "clientBatchId", "fwd-ps-1"))))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();

        String forwardedId = json.readTree(response).get("created").get(0).get("messageId").asText();
        assertThat(messageRepo.jdbcFindById(forwardedId)).get()
                .satisfies(forwarded -> assertThat(forwarded.getStickerId()).isEqualTo(aliceStickerId));
    }

    @Test
    @DisplayName("Bob đọc lịch sử 1:1 → tin sticker cá nhân có đủ url/kích thước để hiển thị")
    void shouldRenderPersonalSticker_inRecipientHistory() throws Exception {
        // FR-031
        sendDm(aliceToken, bobId, aliceStickerId, "cm-ps-hist-1").andExpect(status().isOk());

        mvc.perform(get("/api/chat/dm/" + aliceId + "/messages").header("Authorization", "Bearer " + bobToken))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].sticker.id").value(aliceStickerId))
                .andExpect(jsonPath("$.items[0].sticker.personal").value(true))
                .andExpect(jsonPath("$.items[0].sticker.width").value(512))
                .andExpect(jsonPath("$.items[0].sticker.url").isString());
    }

    private ResultActions sendDm(String token, String peerId, String stickerId, String clientMessageId)
            throws Exception {
        MvcResult async = mvc.perform(post("/api/chat/dm/" + peerId + "/messages")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(Map.of(
                                "stickerId", stickerId, "clientMessageId", clientMessageId))))
                .andExpect(request().asyncStarted())
                .andReturn();
        return mvc.perform(asyncDispatch(async));
    }

    private void cleanDatabase() {
        batchRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        jdbc.update("DELETE FROM stickers WHERE owner_user_id IS NOT NULL");
        jdbc.update("DELETE FROM sticker_images");
        jdbc.update("DELETE FROM personal_sticker_daily_usage");
        userJpa.deleteAll();
    }

    private UserEntity saveUser(String username) {
        return userJpa.save(new UserEntity(newId("u_"), username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                username, Instant.now()));
    }

    private void saveDmConversation(String first, String second) {
        var sorted = first.compareTo(second) <= 0 ? first + "_" + second : second + "_" + first;
        var conversation = conversationRepo.save(new ConversationEntity(
                newId("c_"), "dm", sorted, null, first, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conversation.getId(), first, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conversation.getId(), second, "member", Instant.now()));
    }

    private ConversationEntity saveRoom(String... memberIds) {
        var room = conversationRepo.save(new ConversationEntity(
                newId("c_"), "room", null, "Nhóm sticker", memberIds[0], Instant.now()));
        for (var memberId : memberIds) {
            memberRepo.save(new ConversationMemberEntity(room.getId(), memberId, "member", Instant.now()));
        }
        return room;
    }

    private static String newId(String prefix) {
        return prefix + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }
}
