package com.example.chat.chat.forward;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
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
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * IT cho POST /api/chat/messages/forward (US4).
 *
 * Cover FR-022..FR-028:
 *  - Single + multi recipient
 *  - Nhãn "Đã chuyển tiếp" qua flag isForwarded trên payload
 *  - Idempotent theo clientBatchId
 *  - Self-forward → 400 SELF_FORWARD_NOT_ALLOWED
 *  - Forward tin đã recall → 409 MESSAGE_RECALLED
 *  - Batch quá lớn → 400 BATCH_TOO_LARGE
 *  - Recipient không tồn tại → 400 RECIPIENT_NOT_FOUND (atomic — 0 tin tạo)
 *  - Auto create DM mới với recipient chưa có hội thoại
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class ForwardControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private com.example.chat.chat.poll.PollRepository pollRepo;
    @Autowired private com.example.chat.chat.poll.PollOptionRepository pollOptionRepo;
    @Autowired private com.example.chat.chat.poll.PollVoteRepository pollVoteRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String daveId;
    private String aliceToken;
    private ConversationEntity dmAliceBob;

    @BeforeEach
    void setUp() {
        batchRepo.deleteAll();
        pollVoteRepo.deleteAll();
        pollOptionRepo.deleteAll();
        pollRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice", "Alice").getId();
        bobId = saveUser("bob", "Bob").getId();
        carolId = saveUser("carol", "Carol").getId();
        daveId = saveUser("dave", "Dave").getId();
        aliceToken = jwt.issue(aliceId, "alice");

        dmAliceBob = saveDmConversation(aliceId, bobId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private ConversationEntity saveDmConversation(String a, String b) {
        var sorted = a.compareTo(b) <= 0 ? a + "_" + b : b + "_" + a;
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                "dm", sorted, null, a, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), a, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), b, "member", Instant.now()));
        return conv;
    }

    /** Tạo một room với danh sách member cho trước (member đầu tiên là creator). */
    private ConversationEntity saveRoom(String name, String... memberIds) {
        var room = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                "room", null, name, memberIds[0], Instant.now());
        conversationRepo.save(room);
        for (var memberId : memberIds) {
            memberRepo.save(new ConversationMemberEntity(
                    room.getId(), memberId, "member", Instant.now()));
        }
        return room;
    }

    private MessageEntity seedMessage(ConversationEntity conv, String senderId, String text) {
        var m = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conv.getId(), senderId, null, "text", text, Instant.now());
        return messageRepo.save(m);
    }

    @Nested
    @DisplayName("Happy path")
    class Happy {

        @Test
        @DisplayName("Forward 1 tin × 1 recipient → 200 + tin mới ở DM đích + isForwarded=true + publish realtime")
        // FR-022, FR-023, FR-024
        void singleForward() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "địa chỉ shop X");

            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-001");

            MvcResult result = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.batchId").isString())
                    .andExpect(jsonPath("$.created.length()").value(1))
                    .andExpect(jsonPath("$.created[0].recipientUserId").value(carolId))
                    .andExpect(jsonPath("$.created[0].forwardedFromMessageId").value(msg.getId()))
                    .andReturn();

            String newMsgId = json.readTree(result.getResponse().getContentAsString())
                    .get("created").get(0).get("messageId").asText();
            var created = messageRepo.jdbcFindById(newMsgId).orElseThrow();
            assertThat(created.getText()).isEqualTo("địa chỉ shop X");
            assertThat(created.getSenderId()).isEqualTo(aliceId);
            assertThat(created.isForwarded()).isTrue();
            assertThat(created.getForwardedFromMessageId()).isEqualTo(msg.getId());

            // publish trên channel chat:dm:alice_carol (RT-01: qua outbox → async).
            String expectedChannel = ChannelNames.dm(aliceId, carolId);
            verify(centrifugoClient, timeout(2000)).publish(eq(expectedChannel), any());
        }

        @Test
        @DisplayName("Multi 3 tin × 2 recipient → 6 tin mới, mỗi recipient nhận 3 tin theo đúng thứ tự ts gốc")
        // FR-022, FR-027
        void multiForward() throws Exception {
            var m1 = seedMessage(dmAliceBob, bobId, "tin 1");
            Thread.sleep(5);
            var m2 = seedMessage(dmAliceBob, bobId, "tin 2");
            Thread.sleep(5);
            var m3 = seedMessage(dmAliceBob, bobId, "tin 3");

            var body = Map.of(
                    "messageIds", List.of(m1.getId(), m2.getId(), m3.getId()),
                    "recipientUserIds", List.of(carolId, daveId),
                    "clientBatchId", "fwd-multi-001");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.created.length()").value(6));

            assertThat(batchRepo.count()).isEqualTo(1);
            assertThat(messageRepo.count())
                    .as("3 original + 6 forward = 9 message")
                    .isEqualTo(9);

            // 2 publish (1 per recipient channel)? Thật ra mỗi tin riêng 1 publish:
            // 3 tin × 2 recipient = 6 publish calls.
            verify(centrifugoClient, timeout(2000).times(6)).publish(any(), any());
        }
    }

    @Nested
    @DisplayName("Idempotency")
    class Idempotent {

        @Test
        @DisplayName("Retry cùng clientBatchId → trả response cũ, không tạo tin trùng")
        // FR-027
        void idempotentRetry() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "retry test");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-retry-001");

            MvcResult first = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();
            String firstBatchId = json.readTree(first.getResponse().getContentAsString())
                    .get("batchId").asText();

            long messagesAfterFirst = messageRepo.count();

            MvcResult second = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();
            String secondBatchId = json.readTree(second.getResponse().getContentAsString())
                    .get("batchId").asText();

            assertThat(secondBatchId).isEqualTo(firstBatchId);
            assertThat(messageRepo.count()).isEqualTo(messagesAfterFirst);
        }
    }

    @Nested
    @DisplayName("Validation & domain errors")
    class Errors {

        @Test
        @DisplayName("Self-forward (recipient = caller) → 400 SELF_FORWARD_NOT_ALLOWED, 0 tin tạo")
        // FR-025
        void selfForward() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "x");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(carolId, aliceId), // alice tự forward
                    "clientBatchId", "fwd-self");
            long before = messageRepo.count();

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("SELF_FORWARD_NOT_ALLOWED"));

            assertThat(messageRepo.count()).isEqualTo(before);
        }

        @Test
        @DisplayName("Forward tin đã recall → 409 MESSAGE_RECALLED, 0 tin tạo")
        // FR-026
        void forwardRecalled() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "đã thu hồi");
            msg.setRecalledAt(Instant.now());
            msg.setText(null);
            messageRepo.save(msg);

            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-recall");
            long before = messageRepo.count();

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isConflict())
                    .andExpect(jsonPath("$.error").value("MESSAGE_RECALLED"));

            assertThat(messageRepo.count()).isEqualTo(before);
        }

        @Test
        @DisplayName("Batch quá 20 tin → 400 BATCH_TOO_LARGE")
        // FR-027
        void batchTooManyMessages() throws Exception {
            var ids = new java.util.ArrayList<String>();
            for (int i = 0; i < 21; i++) {
                ids.add(seedMessage(dmAliceBob, aliceId, "m" + i).getId());
            }
            var body = Map.of(
                    "messageIds", ids,
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-big");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("BATCH_TOO_LARGE"));
        }

        @Test
        @DisplayName("Batch quá 10 recipient → 400 BATCH_TOO_LARGE")
        void batchTooManyRecipients() throws Exception {
            var msg = seedMessage(dmAliceBob, aliceId, "x");
            var recipients = new java.util.ArrayList<String>();
            for (int i = 0; i < 11; i++) recipients.add("u_fake_" + i);
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", recipients,
                    "clientBatchId", "fwd-big-recipients");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("BATCH_TOO_LARGE"));
        }

        @Test
        @DisplayName("Recipient không tồn tại → 400 RECIPIENT_NOT_FOUND, atomic 0 tin tạo")
        // FR-027a
        void recipientNotFound() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "y");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(carolId, "u_ghost_000"),
                    "clientBatchId", "fwd-ghost");
            long before = messageRepo.count();

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("RECIPIENT_NOT_FOUND"));

            assertThat(messageRepo.count())
                    .as("atomic — không tạo tin nào dù Carol hợp lệ")
                    .isEqualTo(before);
        }

        @Test
        @DisplayName("Forward tin nằm ngoài DM caller → 404")
        void forwardMessageOutsideDm() throws Exception {
            var convOther = saveDmConversation(bobId, carolId);
            var bobMsg = seedMessage(convOther, bobId, "tin DM Bob-Carol");

            var body = Map.of(
                    "messageIds", List.of(bobMsg.getId()),
                    "recipientUserIds", List.of(daveId),
                    "clientBatchId", "fwd-outside");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Thiếu Authorization → 401")
        void missingToken() throws Exception {
            var body = Map.of(
                    "messageIds", List.of("m_x"),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-no-auth");

            mvc.perform(post("/api/chat/messages/forward")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Forward tới nhóm")
    class ForwardToRoom {

        @Test
        @DisplayName("Forward 1 tin tới nhóm caller là member → 200 + tin mới trong nhóm + publish chat:room:{id}")
        void forwardToRoom_callerIsMember_createsMessageAndPublishes() throws Exception {
            // given — Alice là member của nhóm "Team", forward 1 tin từ DM Alice-Bob
            var room = saveRoom("Team", aliceId, carolId, daveId);
            var msg = seedMessage(dmAliceBob, bobId, "báo cáo tuần");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientRoomIds", List.of(room.getId()),
                    "clientBatchId", "fwd-room-001");

            // when
            MvcResult result = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    // then
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.created.length()").value(1))
                    .andExpect(jsonPath("$.created[0].conversationId").value(room.getId()))
                    .andExpect(jsonPath("$.created[0].recipientUserId").doesNotExist())
                    .andReturn();

            String newMsgId = json.readTree(result.getResponse().getContentAsString())
                    .get("created").get(0).get("messageId").asText();
            var created = messageRepo.jdbcFindById(newMsgId).orElseThrow();
            assertThat(created.getConversationId()).isEqualTo(room.getId());
            assertThat(created.getSenderId()).isEqualTo(aliceId);
            assertThat(created.isForwarded()).isTrue();

            verify(centrifugoClient, timeout(2000)).publish(eq(ChannelNames.room(room.getId())), any());
        }

        @Test
        @DisplayName("Forward tới nhóm mà caller không phải member → 403 NOT_A_MEMBER, 0 tin tạo")
        void forwardToRoom_callerNotMember_returns403() throws Exception {
            // given — nhóm chỉ gồm Bob & Carol, Alice không phải member
            var room = saveRoom("Bob&Carol", bobId, carolId);
            var msg = seedMessage(dmAliceBob, bobId, "x");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientRoomIds", List.of(room.getId()),
                    "clientBatchId", "fwd-room-forbidden");
            long before = messageRepo.count();

            // when / then
            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));

            assertThat(messageRepo.count()).isEqualTo(before);
        }

        @Test
        @DisplayName("Forward tới roomId không tồn tại → 400 RECIPIENT_ROOM_NOT_FOUND")
        void forwardToRoom_roomNotFound_returns400() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "x");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientRoomIds", List.of("c_ghost_room_000"),
                    "clientBatchId", "fwd-room-ghost");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("RECIPIENT_ROOM_NOT_FOUND"));
        }

        @Test
        @DisplayName("Không chọn người nhận nào (user lẫn room đều rỗng) → 400 NO_RECIPIENTS")
        void forward_noRecipients_returns400() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "x");
            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(),
                    "recipientRoomIds", List.of(),
                    "clientBatchId", "fwd-no-recipients");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("NO_RECIPIENTS"));
        }
    }

    @Nested
    @DisplayName("DM auto-creation")
    class AutoCreate {

        @Test
        @DisplayName("Recipient chưa có DM với caller → server tự khởi tạo DM mới + member rows")
        // FR-028
        void autoCreateDmForNewRecipient() throws Exception {
            var msg = seedMessage(dmAliceBob, bobId, "share to dave");
            long convCountBefore = conversationRepo.count(); // 1 (Alice-Bob)

            var body = Map.of(
                    "messageIds", List.of(msg.getId()),
                    "recipientUserIds", List.of(daveId), // Alice chưa có DM với Dave
                    "clientBatchId", "fwd-newdm");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.created[0].recipientUserId").value(daveId));

            assertThat(conversationRepo.count())
                    .as("server tạo thêm 1 DM Alice-Dave")
                    .isEqualTo(convCountBefore + 1);

            // Verify publish trên channel mới (RT-01: qua outbox → async).
            verify(centrifugoClient, timeout(2000)).publish(
                    eq(ChannelNames.dm(aliceId, daveId)), any());
        }
    }

    @Nested
    @DisplayName("Forward giữ nguyên nội dung (BE-04)")
    class ContentFidelity {

        @Test
        @DisplayName("Forward tin ảnh → tin mới giữ content_type + đủ field attachment (không hạ về text), reload không mất nội dung")
        // BE-04: forward phải bảo toàn attachment để realtime == history reload
        void forwardAttachment_preservesContentTypeAndAttachment() throws Exception {
            // given — tin ảnh trong DM Alice-Bob (Bob gửi)
            var img = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dmAliceBob.getId(), bobId, null, "image", null, Instant.now());
            img.setAttachmentUrl("https://cdn.example.com/pic.jpg");
            img.setAttachmentMime("image/jpeg");
            img.setAttachmentSize(2048L);
            img.setAttachmentName("pic.jpg");
            img.setAttachmentWidth(800);
            img.setAttachmentHeight(600);
            messageRepo.save(img);

            var body = Map.of(
                    "messageIds", List.of(img.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-img-001");

            // when
            MvcResult result = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();

            // then — tin forward lưu ĐỦ field (trước BE-04 sẽ là content_type "text" + attachment null)
            String newMsgId = json.readTree(result.getResponse().getContentAsString())
                    .get("created").get(0).get("messageId").asText();
            var created = messageRepo.jdbcFindById(newMsgId).orElseThrow();
            assertThat(created.getContentType())
                    .as("giữ nguyên loại nội dung của tin gốc")
                    .isEqualTo("image");
            assertThat(created.getAttachmentUrl()).isEqualTo("https://cdn.example.com/pic.jpg");
            assertThat(created.getAttachmentMime()).isEqualTo("image/jpeg");
            assertThat(created.getAttachmentName()).isEqualTo("pic.jpg");
            assertThat(created.getAttachmentSize()).isEqualTo(2048L);
            assertThat(created.isForwarded()).isTrue();

            // realtime vẫn publish trên channel DM đích (payload build từ entity đã lưu).
            verify(centrifugoClient, timeout(2000)).publish(
                    eq(ChannelNames.dm(aliceId, carolId)), any());
        }
    }

    @Nested
    @DisplayName("Chọn có đính kèm mô tả của ảnh hay không")
    class IncludeCaption {

        private static final String CAPTION = "Bảng giá mới https://example.com/gia";
        private static final MessageTextFormat BOLD_FIRST_WORDS = new MessageTextFormat(
                MessageTextFormat.CURRENT_VERSION,
                List.of(new MessageTextFormat.Span(
                        0, 8, true, null, null, null, null, null, null)),
                List.of());

        @Test
        @DisplayName("includeCaption=false với ảnh kèm chữ → tin mới giữ ảnh, không còn chữ, định dạng lẫn thẻ link")
        void forwardImage_captionExcluded_keepsOnlyAttachment() throws Exception {
            var captionedImage = seedCaptionedImage();

            var forwarded = forwardToCarol(captionedImage, false);

            assertThat(forwarded.getContentType()).isEqualTo("image");
            assertThat(forwarded.getAttachmentUrl()).isEqualTo(captionedImage.getAttachmentUrl());
            assertThat(forwarded.getText()).as("chữ của ảnh gốc không được gửi đi").isNull();
            assertThat(forwarded.getTextFormat()).as("định dạng thuộc về phần chữ đã bỏ").isNull();
            assertThat(forwarded.isHasUrl()).as("link nằm trong phần chữ đã bỏ").isFalse();
            assertThat(forwarded.getFirstUrl()).isNull();
            assertThat(forwarded.getLinkTitle()).isNull();
        }

        @Test
        @DisplayName("includeCaption=true với ảnh kèm chữ → tin mới giữ cả ảnh, chữ, định dạng và thẻ link")
        void forwardImage_captionIncluded_keepsCaption() throws Exception {
            var captionedImage = seedCaptionedImage();

            var forwarded = forwardToCarol(captionedImage, true);

            assertThat(forwarded.getAttachmentUrl()).isEqualTo(captionedImage.getAttachmentUrl());
            assertThat(forwarded.getText()).isEqualTo(CAPTION);
            assertThat(forwarded.getTextFormat()).isEqualTo(captionedImage.getTextFormat());
            assertThat(forwarded.getFirstUrl()).isEqualTo("https://example.com/gia");
            assertThat(forwarded.getLinkTitle()).isEqualTo("Bảng giá");
        }

        @Test
        @DisplayName("App cũ không gửi includeCaption → vẫn chuyển tiếp kèm chữ như trước")
        void forwardImage_fieldMissing_keepsCaption() throws Exception {
            var forwarded = forwardToCarol(seedCaptionedImage(), null);

            assertThat(forwarded.getText()).isEqualTo(CAPTION);
        }

        @Test
        @DisplayName("includeCaption=false với tin chỉ có chữ → vẫn gửi nguyên văn, không tạo tin rỗng")
        void forwardTextMessage_captionExcluded_keepsText() throws Exception {
            var textMessage = seedMessage(dmAliceBob, bobId, "hẹn 9h sáng mai");

            var forwarded = forwardToCarol(textMessage, false);

            assertThat(forwarded.getText()).isEqualTo("hẹn 9h sáng mai");
        }

        private MessageEntity seedCaptionedImage() {
            var image = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dmAliceBob.getId(), bobId, null, "image", CAPTION, Instant.now());
            image.setAttachmentUrl("https://cdn.example.com/bang-gia.jpg");
            image.setAttachmentMime("image/jpeg");
            image.setAttachmentSize(2048L);
            image.setAttachmentName("bang-gia.jpg");
            image.setTextFormat(BOLD_FIRST_WORDS);
            image.setHasUrl(true);
            image.setFirstUrl("https://example.com/gia");
            image.setLinkTitle("Bảng giá");
            return messageRepo.save(image);
        }

        /** @param includeCaption null → không gửi field, giống app bản cũ. */
        private MessageEntity forwardToCarol(MessageEntity source, Boolean includeCaption)
                throws Exception {
            var body = new HashMap<String, Object>(Map.of(
                    "messageIds", List.of(source.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-caption-001"));
            if (includeCaption != null) {
                body.put("includeCaption", includeCaption);
            }
            var result = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();
            String forwardedId = json.readTree(result.getResponse().getContentAsString())
                    .get("created").get(0).get("messageId").asText();
            return messageRepo.jdbcFindById(forwardedId).orElseThrow();
        }
    }

    @Nested
    @DisplayName("Chuyển tiếp bình chọn và nhắc hẹn")
    class PollAndAppointment {

        /** Tạo bình chọn trong DM Alice-Bob qua API, trả payload tin card poll. */
        private com.fasterxml.jackson.databind.JsonNode createPollInDmAliceBob() throws Exception {
            var body = Map.of(
                    "peerId", bobId,
                    "question", "Ăn trưa ở đâu?",
                    "options", List.of("Cơm gà", "Bún bò"),
                    "allowMultiple", false);
            String resp = mvc.perform(post("/api/polls")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn().getResponse()
                    .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
            return json.readTree(resp);
        }

        @Test
        @DisplayName("Chuyển tiếp tin bình chọn → tin mới trỏ về bình chọn GỐC (không nhân bản)")
        // FR-044 (026): chia sẻ dùng cơ chế chuyển tiếp sẵn có, bình chọn vẫn là một bản duy nhất
        void forwardPoll_keepsOriginalPollReference() throws Exception {
            // given — bình chọn của Alice trong DM Alice-Bob
            var pollMessage = createPollInDmAliceBob();
            String pollId = pollMessage.path("poll").path("id").asText();
            String pollMessageId = pollMessage.path("id").asText();

            var body = Map.of(
                    "messageIds", List.of(pollMessageId),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-poll-001");

            // when
            MvcResult result = mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk())
                    .andReturn();

            // then — tin đích giữ content_type + pollId của bản gốc
            String newMsgId = json.readTree(result.getResponse().getContentAsString())
                    .get("created").get(0).get("messageId").asText();
            var created = messageRepo.jdbcFindById(newMsgId).orElseThrow();
            assertThat(created.getContentType()).isEqualTo("poll");
            assertThat(created.getPollId())
                    .as("tin chia sẻ trỏ về bình chọn gốc, không tạo bình chọn mới")
                    .isEqualTo(pollId);
            assertThat(created.isForwarded()).isTrue();
            assertThat(pollRepo.count()).as("không sinh thêm bình chọn nào").isEqualTo(1);
        }

        @Test
        @DisplayName("Tin bình chọn đã chuyển tiếp → ẩn danh sách người bình chọn, giữ số phiếu")
        void forwardedPoll_hidesVoterIdsButKeepsCounts() throws Exception {
            // given — Bob bỏ phiếu cho phương án đầu trong bình chọn gốc
            var pollMessage = createPollInDmAliceBob();
            String pollId = pollMessage.path("poll").path("id").asText();
            String firstOptionId = pollMessage.path("poll").path("options").get(0).path("id").asText();
            String bobToken = jwt.issue(bobId, "bob");
            mvc.perform(post("/api/polls/" + pollId + "/vote")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("optionIds", List.of(firstOptionId)))))
                    .andExpect(status().isOk());

            // when — Alice chia sẻ tin bình chọn sang Carol
            var body = Map.of(
                    "messageIds", List.of(pollMessage.path("id").asText()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-poll-002");
            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isOk());

            // then — lịch sử DM Alice-Carol: còn số phiếu, mất danh sách người bình chọn
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .get("/api/chat/dm/" + carolId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].contentType").value("poll"))
                    .andExpect(jsonPath("$.items[0].poll.id").value(pollId))
                    .andExpect(jsonPath("$.items[0].poll.totalVoters").value(1))
                    .andExpect(jsonPath("$.items[0].poll.options[0].voteCount").value(1))
                    .andExpect(jsonPath("$.items[0].poll.options[0].voterIds.length()").value(0));

            // và bản gốc trong DM Alice-Bob vẫn hiện đủ người bình chọn
            mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                            .get("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].poll.options[0].voterIds[0]").value(bobId));
        }

        @Test
        @DisplayName("Chuyển tiếp tin nhắc hẹn → 400 FORWARD_NOT_SUPPORTED, 0 tin tạo")
        void forwardAppointment_returns400() throws Exception {
            // given — tin nhắc hẹn trong DM Alice-Bob
            var appointmentMessage = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dmAliceBob.getId(), aliceId, null, "appointment", null, Instant.now());
            appointmentMessage.setAppointmentId("appt_" + UUID.randomUUID());
            messageRepo.save(appointmentMessage);
            long messageCountBefore = messageRepo.count();

            var body = Map.of(
                    "messageIds", List.of(appointmentMessage.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-appt-001");

            // when / then
            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FORWARD_NOT_SUPPORTED"));

            assertThat(messageRepo.count()).isEqualTo(messageCountBefore);
        }

        @Test
        @DisplayName("Batch lẫn tin thường + nhắc hẹn → 400, rollback cả batch (tin thường cũng không được tạo)")
        void forwardBatchWithAppointment_rollsBackEverything() throws Exception {
            var normal = seedMessage(dmAliceBob, bobId, "hẹn gặp nhé");
            var appointmentMessage = new MessageEntity(
                    "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                    dmAliceBob.getId(), aliceId, null, "appointment", null, Instant.now());
            appointmentMessage.setAppointmentId("appt_" + UUID.randomUUID());
            messageRepo.save(appointmentMessage);
            long messageCountBefore = messageRepo.count();

            var body = Map.of(
                    "messageIds", List.of(normal.getId(), appointmentMessage.getId()),
                    "recipientUserIds", List.of(carolId),
                    "clientBatchId", "fwd-appt-002");

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(body)))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("FORWARD_NOT_SUPPORTED"));

            assertThat(messageRepo.count()).isEqualTo(messageCountBefore);
        }
    }
}
