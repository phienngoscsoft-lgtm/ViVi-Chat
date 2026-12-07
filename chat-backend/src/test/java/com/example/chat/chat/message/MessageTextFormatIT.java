package com.example.chat.chat.message;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.format.MessageTextFormat;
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
import java.util.ArrayList;
import java.util.List;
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
 * Feature 040 — trường {@code format} trên 3 endpoint gửi tin, chuyển tiếp và thu hồi.
 *
 * <p>Xem {@code specs/040-rich-text-formatting/contracts/message-format-api.yaml}.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("Định dạng văn bản tin nhắn (feature 040)")
class MessageTextFormatIT {

    private static final String LIST_TEXT = "Họp gấp\n• Báo cáo";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice040", "Alice").getId();
        bobId = saveUser("bob040", "Bob").getId();
        carolId = saveUser("carol040", "Carol").getId();
        aliceToken = jwt.issue(aliceId, "alice040");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private Map<String, Object> boldRedTitleWithBulletList() {
        return Map.of(
                "text", LIST_TEXT,
                "format", Map.of(
                        "v", 1,
                        "spans", List.of(Map.of("s", 0, "e", 7, "b", true, "color", "red")),
                        "lists", List.of(Map.of("line", 1, "type", "bullet", "level", 1))));
    }

    private MvcResult postAsync(String path, Object body) throws Exception {
        return mvc.perform(post(path)
                        .header("Authorization", "Bearer " + aliceToken)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(request().asyncStarted())
                .andReturn();
    }

    private String sendDmAndReturnId(Object body) throws Exception {
        var result = mvc.perform(asyncDispatch(postAsync("/api/chat/dm/" + bobId + "/messages", body)))
                .andExpect(status().isOk())
                .andReturn();
        return json.readTree(result.getResponse().getContentAsString()).get("id").asText();
    }

    @Nested
    @DisplayName("POST gửi tin kèm format")
    class Send {

        @Test
        @DisplayName("Tin 1:1 có đậm + màu + danh sách → 200, payload trả format, DB lưu format")
        void shouldPersistAndReturnFormat_whenSendingDm() throws Exception {
            // FR-001, FR-020
            var async = postAsync("/api/chat/dm/" + bobId + "/messages", boldRedTitleWithBulletList());

            var result = mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.text").value(LIST_TEXT))
                    .andExpect(jsonPath("$.format.v").value(1))
                    .andExpect(jsonPath("$.format.spans[0].s").value(0))
                    .andExpect(jsonPath("$.format.spans[0].e").value(7))
                    .andExpect(jsonPath("$.format.spans[0].b").value(true))
                    .andExpect(jsonPath("$.format.spans[0].color").value("red"))
                    .andExpect(jsonPath("$.format.lists[0].type").value("bullet"))
                    .andReturn();

            String id = json.readTree(result.getResponse().getContentAsString()).get("id").asText();
            MessageTextFormat stored = messageRepo.jdbcFindById(id).orElseThrow().getTextFormat();
            assertThat(stored).isNotNull();
            assertThat(stored.spans()).hasSize(1);
            assertThat(stored.lists()).hasSize(1);
        }

        @Test
        @DisplayName("Tin nhóm có format → 200 và payload trả format")
        void shouldReturnFormat_whenSendingToRoom() throws Exception {
            var room = new ConversationEntity(
                    "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    ConversationEntity.TYPE_ROOM, null, "Nhóm 040", aliceId, Instant.now());
            conversationRepo.save(room);
            memberRepo.save(new ConversationMemberEntity(room.getId(), aliceId,
                    ConversationMemberEntity.ROLE_ADMIN, Instant.now()));
            memberRepo.save(new ConversationMemberEntity(room.getId(), bobId,
                    ConversationMemberEntity.ROLE_MEMBER, Instant.now()));

            var async = postAsync("/api/rooms/" + room.getId() + "/messages", boldRedTitleWithBulletList());

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.format.spans[0].b").value(true))
                    .andExpect(jsonPath("$.format.lists[0].line").value(1));
        }

        @Test
        @DisplayName("Tin vào kho cá nhân có format → 200 và payload trả format")
        void shouldReturnFormat_whenSendingToMyDocuments() throws Exception {
            var async = postAsync("/api/me/documents/messages", boldRedTitleWithBulletList());

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.format.spans[0].color").value("red"));
        }

        @Test
        @DisplayName("Tin không gửi format → payload không có format, như trước feature 040")
        void shouldOmitFormat_whenPlainMessage() throws Exception {
            // FR-023
            var async = postAsync("/api/chat/dm/" + bobId + "/messages", Map.of("text", "chào Bob"));

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.format").doesNotExist());
        }
    }

    @Nested
    @DisplayName("Format sai hoặc quá lớn")
    class Invalid {

        @Test
        @DisplayName("Màu lạ + vị trí vượt chuỗi → 200, chữ vẫn lưu, định dạng sai bị bỏ")
        void shouldDropInvalidFormat_butKeepText() throws Exception {
            // FR-020
            var body = Map.of("text", "abc", "format", Map.of("v", 1, "spans", List.of(
                    Map.of("s", 0, "e", 99, "b", true),
                    Map.of("s", 0, "e", 3, "color", "pink"))));

            var async = postAsync("/api/chat/dm/" + bobId + "/messages", body);

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.text").value("abc"))
                    .andExpect(jsonPath("$.format").doesNotExist());
        }

        @Test
        @DisplayName("501 đoạn định dạng (trần mặc định 500) → 400 FORMAT_TOO_LARGE")
        void shouldReturn400_whenTooManySpans() throws Exception {
            // FR-021
            var spans = new ArrayList<Map<String, Object>>();
            for (int i = 0; i < 501; i++) {
                spans.add(Map.of("s", i * 2, "e", i * 2 + 1, "b", true));
            }
            var body = Map.of("text", "a".repeat(1100), "format", Map.of("v", 1, "spans", spans));

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FORMAT_TOO_LARGE"));
        }
    }

    @Nested
    @DisplayName("Chuyển tiếp và thu hồi")
    class ForwardAndRecall {

        @Test
        @DisplayName("Chuyển tiếp tin có format → tin mới giữ nguyên format")
        void shouldKeepFormat_whenForwarding() throws Exception {
            // FR-030
            String sourceId = sendDmAndReturnId(boldRedTitleWithBulletList());
            var body = Map.of(
                    "messageIds", List.of(sourceId),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-040");

            var result = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();

            String forwardedId = json.readTree(result.getResponse().getContentAsString())
                    .get("created").get(0).get("messageId").asText();
            var forwarded = messageRepo.jdbcFindById(forwardedId).orElseThrow();
            assertThat(forwarded.getTextFormat())
                    .as("tin chuyển tiếp mang đúng định dạng của tin gốc")
                    .isEqualTo(messageRepo.jdbcFindById(sourceId).orElseThrow().getTextFormat());
        }

        @Test
        @DisplayName("Thu hồi tin có format → định dạng bị xoá cùng nội dung")
        void shouldClearFormat_whenRecalled() throws Exception {
            String id = sendDmAndReturnId(boldRedTitleWithBulletList());

            mvc.perform(post("/api/chat/messages/" + id + "/recall")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk());

            assertThat(messageRepo.jdbcFindById(id).orElseThrow().getTextFormat()).isNull();
        }
    }
}
