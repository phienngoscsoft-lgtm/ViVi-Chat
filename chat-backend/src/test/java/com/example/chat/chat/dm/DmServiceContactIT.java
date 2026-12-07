package com.example.chat.chat.dm;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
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
import java.util.HashMap;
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
 * Feature 012 — IT cho path "gửi danh thiếp" qua endpoint hiện hữu
 * {@code POST /api/chat/dm/{peerId}/messages}.
 *
 * <ul>
 *   <li>Happy: gửi contact → 200 + contentType=contact + 4 cột persist + payload field `contact` đủ</li>
 *   <li>INVALID_CONTACT khi userId không tồn tại</li>
 *   <li>Tên/username/avatar luôn lấy từ hồ sơ thật, bỏ qua giá trị client (SEC-13)</li>
 *   <li>CONFLICTING_FIELDS khi vừa có text vừa có contact</li>
 *   <li>Idempotency clientMessageId trên path contact</li>
 * </ul>
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class DmServiceContactIT {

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
    private String charlieId;
    private String aliceToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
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

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }


    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private Map<String, Object> contactBody(String userId, String username, String displayName) {
        var c = new HashMap<String, Object>();
        c.put("userId", userId);
        c.put("username", username);
        c.put("displayName", displayName);
        return c;
    }

    @Nested
    @DisplayName("Happy path")
    class Happy {

        @Test
        @DisplayName("Gửi contact hợp lệ → 200 + payload có contentType=contact + sticker null + contact field đủ")
        void sendContactOk() throws Exception {
            var contact = contactBody(charlieId, "charlie", "Charlie");
            var body = new HashMap<String, Object>();
            body.put("contact", contact);
            body.put("clientMessageId", "cm-contact-1");

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("contact"))
                    .andExpect(jsonPath("$.text").doesNotExist())
                    .andExpect(jsonPath("$.contact.userId").value(charlieId))
                    .andExpect(jsonPath("$.contact.username").value("charlie"))
                    .andExpect(jsonPath("$.contact.displayName").value("Charlie"));

            // Verify DB persist 4 cột
            var saved = messageRepo.jdbcFindBySenderIdAndClientMessageId(aliceId, "cm-contact-1");
            assertThat(saved).isPresent();
            assertThat(saved.get().getContentType()).isEqualTo("contact");
            assertThat(saved.get().getContactUserId()).isEqualTo(charlieId);
            assertThat(saved.get().getContactUsername()).isEqualTo("charlie");
            assertThat(saved.get().getContactDisplayName()).isEqualTo("Charlie");
            assertThat(saved.get().getText()).isNull();
        }

        @Test
        @DisplayName("SEC-13: Client gửi tên giả + avatarUrl ngoài → server bỏ qua, lưu hồ sơ thật của người được giới thiệu")
        void sendContact_spoofedFields_areReplacedByRealProfile() throws Exception {
            // given — danh thiếp mang userId của Charlie nhưng tên/ảnh giả mạo
            var contact = contactBody(charlieId, "giamdoc", "Giám đốc X");
            contact.put("avatarUrl", "http://may-chu-ngoai/pixel.png");
            var body = new HashMap<String, Object>();
            body.put("contact", contact);
            body.put("clientMessageId", "cm-contact-spoof");

            // when
            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            // then
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contact.username").value("charlie"))
                    .andExpect(jsonPath("$.contact.displayName").value("Charlie"));

            var saved = messageRepo.jdbcFindBySenderIdAndClientMessageId(aliceId, "cm-contact-spoof").orElseThrow();
            assertThat(saved.getContactDisplayName()).isEqualTo("Charlie");
            assertThat(saved.getContactAvatarUrl())
                    .as("Charlie chưa có avatar → không lưu URL client gửi lên")
                    .isNull();
        }

        @Test
        @DisplayName("Idempotency: cùng clientMessageId gửi 2 lần → 1 tin trong DB")
        void idempotencyOnContact() throws Exception {
            var contact = contactBody(charlieId, "charlie", "Charlie");
            var body = new HashMap<String, Object>();
            body.put("contact", contact);
            body.put("clientMessageId", "cm-idem-contact");

            for (int i = 0; i < 2; i++) {
                MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content(json.writeValueAsString(body)))
                        .andExpect(request().asyncStarted())
                        .andReturn();
                mvc.perform(asyncDispatch(async)).andExpect(status().isOk());
            }

            long count = messageRepo.findAll().stream()
                    .filter(m -> "cm-idem-contact".equals(m.getClientMessageId()))
                    .count();
            assertThat(count).isEqualTo(1);
        }
    }

    @Nested
    @DisplayName("Validation errors")
    class Errors {

        @Test
        @DisplayName("contact.userId không tồn tại → 400 INVALID_CONTACT")
        void invalidContactUserId() throws Exception {
            var contact = contactBody("u_fake", "ghost", "Ghost");
            var body = new HashMap<String, Object>();
            body.put("contact", contact);
            body.put("clientMessageId", "cm-err-1");

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_CONTACT"));
        }

        @Test
        @DisplayName("contact chỉ có userId → 200, username/tên lấy từ hồ sơ thật")
        void onlyUserId_fillsFromProfile() throws Exception {
            var contact = new HashMap<String, Object>();
            contact.put("userId", charlieId);
            var body = new HashMap<String, Object>();
            body.put("contact", contact);
            body.put("clientMessageId", "cm-contact-id-only");

            MvcResult async = mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(request().asyncStarted())
                    .andReturn();

            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contact.username").value("charlie"))
                    .andExpect(jsonPath("$.contact.displayName").value("Charlie"));
        }

        @Test
        @DisplayName("Vừa text vừa contact → 400 CONFLICTING_FIELDS")
        void textAndContactBothSet() throws Exception {
            var contact = contactBody(charlieId, "charlie", "Charlie");
            var body = new HashMap<String, Object>();
            body.put("text", "hi");
            body.put("contact", contact);
            body.put("clientMessageId", "cm-err-3");

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("CONFLICTING_FIELDS"));
        }

        @Test
        @DisplayName("Không có text, attachment, sticker, contact → 400 EMPTY_MESSAGE")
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
