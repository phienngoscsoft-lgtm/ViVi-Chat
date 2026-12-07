package com.example.chat.chat.attachment;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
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
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import reactor.core.publisher.Mono;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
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
 * Feature 016 (US1) — IT kiểm soát quyền tải file đính kèm.
 * FR-002: chỉ thành viên hội thoại được cấp link; FR-005: tin recall/xoá →
 * từ chối; FR-006: rời nhóm mất quyền; FR-016: payload đính sẵn link ký.
 *
 * <p>StorageClient mock — không cần MinIO thật; presigned URL fake có chữ ký
 * nhận diện được trong assertion.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AttachmentAccessControlIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AttachmentRepository attachmentRepo;
    @Autowired private AppJwtService jwt;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private String aliceId;
    private String bobId;
    private String charlieId;
    private String aliceToken;
    private String bobToken;
    private String charlieToken;

    @BeforeEach
    void setUp() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        attachmentRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var charlie = saveUser("charlie", "Charlie");
        aliceId = alice.getId();
        bobId = bob.getId();
        charlieId = charlie.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");
        charlieToken = jwt.issue(charlieId, "charlie");

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        when(storageClient.upload(anyString(), any(), anyString()))
                .thenAnswer(inv -> "http://localhost:9000/chat-attachments/" + inv.getArgument(0));
        when(storageClient.presignGet(anyString(), any()))
                .thenAnswer(inv -> "http://localhost:9000/chat-attachments/"
                        + inv.getArgument(0) + "?X-Amz-Signature=test-sig");
        when(storageClient.readFirstBytes(anyString(), anyInt())).thenReturn(null);
    }

    @Nested
    @DisplayName("Luồng DM — upload, gửi tin, refresh link")
    class DmFlow {

        @Test
        @DisplayName("Thành viên DM gửi ảnh → payload có attachment.id/url ký/urlExpiresAt (FR-016)")
        void sendImage_payloadContainsSignedAttachment() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);

            MvcResult async = sendDmAttachment(aliceToken, bobId, attachmentId);
            mvc.perform(asyncDispatch(async))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.contentType").value("image"))
                    .andExpect(jsonPath("$.attachment.id").value(attachmentId))
                    .andExpect(jsonPath("$.attachment.url")
                            .value(org.hamcrest.Matchers.containsString("X-Amz-Signature")))
                    .andExpect(jsonPath("$.attachment.urlExpiresAt").isNumber());

            // Row chuyển ATTACHED cùng transaction gửi tin (FR-008).
            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            assertThat(row.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
            assertThat(row.getAttachedAt()).isNotNull();
        }

        @Test
        @DisplayName("History DM trả attachment kèm link ký tươi (FR-013/FR-016)")
        void history_containsSignedAttachment() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);
            mvc.perform(asyncDispatch(sendDmAttachment(aliceToken, bobId, attachmentId)))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/chat/dm/" + aliceId + "/messages")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].attachment.id").value(attachmentId))
                    .andExpect(jsonPath("$.items[0].attachment.url")
                            .value(org.hamcrest.Matchers.containsString("X-Amz-Signature")))
                    .andExpect(jsonPath("$.items[0].attachment.urlExpiresAt").isNumber());
        }

        @Test
        @DisplayName("Cả hai thành viên DM refresh link → 200 + url + expiresAt (FR-002)")
        void bothMembers_canRefreshUrl() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);
            mvc.perform(asyncDispatch(sendDmAttachment(aliceToken, bobId, attachmentId)))
                    .andExpect(status().isOk());

            for (String token : new String[]{aliceToken, bobToken}) {
                mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                                .header("Authorization", "Bearer " + token))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.url")
                                .value(org.hamcrest.Matchers.containsString("X-Amz-Signature")))
                        .andExpect(jsonPath("$.expiresAt").isNumber());
            }
        }

        @Test
        @DisplayName("Người ngoài hội thoại refresh link → 403 FORBIDDEN (FR-002)")
        void nonMember_returns403() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);
            mvc.perform(asyncDispatch(sendDmAttachment(aliceToken, bobId, attachmentId)))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + charlieToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Thiếu token → 401 (FR-001 tầng API)")
        void missingToken_returns401() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);

            mvc.perform(get("/api/attachments/" + attachmentId + "/url"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Tin đã recall → refresh link bị 403 (FR-005)")
        void recalledMessage_returns403() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);
            mvc.perform(asyncDispatch(sendDmAttachment(aliceToken, bobId, attachmentId)))
                    .andExpect(status().isOk());

            MessageEntity msg = messageRepo.findAll().get(0);
            msg.setRecalledAt(Instant.now());
            messageRepo.jdbcSave(msg);

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Attachment đã DELETED → 404 (không lộ tồn tại object)")
        void deletedAttachment_returns404() throws Exception {
            String attachmentId = uploadPngAs(aliceToken);
            mvc.perform(asyncDispatch(sendDmAttachment(aliceToken, bobId, attachmentId)))
                    .andExpect(status().isOk());

            var row = attachmentRepo.findById(attachmentId).orElseThrow();
            row.setStatus(AttachmentEntity.Status.DELETED);
            attachmentRepo.save(row);

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("Luồng nhóm — quyền theo membership hiện tại")
    class RoomFlow {

        private String roomId;
        private String attachmentId;

        @BeforeEach
        void seedRoomWithAttachment() {
            roomId = "conv_room_" + UUID.randomUUID().toString().substring(0, 8);
            conversationRepo.save(new ConversationEntity(
                    roomId, "room", null, "Team", aliceId, Instant.now()));
            memberRepo.save(new ConversationMemberEntity(roomId, aliceId, "admin", Instant.now()));
            memberRepo.save(new ConversationMemberEntity(roomId, bobId, "member", Instant.now()));

            attachmentId = "att_" + UUID.randomUUID().toString().replace("-", "").substring(0, 20);
            String objectKey = "img/2026/07/" + attachmentId + ".png";
            var attachment = new AttachmentEntity(attachmentId, aliceId, objectKey,
                    "image/png", 123L, "room.png", 10, 10, null, true, Instant.now());
            attachment.setStatus(AttachmentEntity.Status.ATTACHED);
            attachment.setAttachedAt(Instant.now());
            attachmentRepo.save(attachment);

            var msg = new MessageEntity("m_" + UUID.randomUUID().toString()
                    .replace("-", "").substring(0, 20),
                    roomId, aliceId, null, "image", null, Instant.now());
            msg.setAttachmentId(attachmentId);
            msg.setAttachmentObjectKey(objectKey);
            msg.setAttachmentMime("image/png");
            messageRepo.jdbcSave(msg);
        }

        @Test
        @DisplayName("Thành viên nhóm refresh link → 200 (FR-002)")
        void roomMember_canRefreshUrl() throws Exception {
            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.url")
                            .value(org.hamcrest.Matchers.containsString("X-Amz-Signature")));
        }

        @Test
        @DisplayName("Thành viên đã rời nhóm → 403 ngay lập tức (FR-006)")
        void removedMember_returns403() throws Exception {
            memberRepo.deleteById(new ConversationMemberEntity.Key(roomId, bobId));

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isForbidden());
        }
    }

    // --- helpers ---

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    /** Upload PNG thật qua multipart (verified=true) và trả attachmentId. */
    private String uploadPngAs(String token) throws Exception {
        var file = new MockMultipartFile("file", "test.png", "image/png", pngBytes());
        MvcResult res = mvc.perform(multipart("/api/attachments").file(file)
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").isString())
                .andReturn();
        return json.readTree(res.getResponse().getContentAsString()).get("id").asText();
    }

    private MvcResult sendDmAttachment(String token, String peerId, String attachmentId)
            throws Exception {
        var body = Map.of("attachment", Map.of("attachmentId", attachmentId));
        return mvc.perform(post("/api/chat/dm/" + peerId + "/messages")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(json.writeValueAsString(body)))
                .andExpect(request().asyncStarted())
                .andReturn();
    }

    private static byte[] pngBytes() throws Exception {
        BufferedImage img = new BufferedImage(8, 8, BufferedImage.TYPE_INT_ARGB);
        try (var out = new ByteArrayOutputStream()) {
            ImageIO.write(img, "png", out);
            return out.toByteArray();
        }
    }
}
