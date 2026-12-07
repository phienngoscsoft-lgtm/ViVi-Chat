package com.example.chat.chat.sticker.personal;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.sticker.StickerEntity;
import com.example.chat.chat.sticker.StickerPackEntity;
import com.example.chat.chat.sticker.StickerPackRepository;
import com.example.chat.chat.sticker.StickerRepository;
import com.example.chat.chat.userstate.UserMessageHiddenEntity;
import com.example.chat.chat.userstate.UserMessageHiddenRepository;
import com.example.chat.common.TestImages;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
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
import org.springframework.test.web.servlet.ResultActions;
import reactor.core.publisher.Mono;

import java.awt.Color;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.matches;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.multipart;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 039 — IT "Sticker của tôi" qua MockMvc + Postgres test. {@link StorageClient}
 * được mock (không cần MinIO thật) để đếm chính xác số lần tải lên / xoá object.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@DisplayName("PersonalStickerController — Sticker của tôi")
class PersonalStickerControllerIT {

    private static final String PUBLIC_BASE = "http://localhost:9000/chat-attachments/";
    private static final String PERSONAL_OBJECT_KEY = "sticker/personal/[0-9a-f]{64}\\.(png|jpg)";

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private UserMessageHiddenRepository hiddenRepo;
    @Autowired private StickerRepository stickerRepo;
    @Autowired private StickerPackRepository packRepo;
    @Autowired private StickerImageRepository imageRepo;

    @MockBean private StorageClient storage;
    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String carolId;
    private String aliceToken;
    private String bobToken;
    private String carolToken;
    private ConversationEntity dmAliceBob;

    @BeforeEach
    void setUp() {
        cleanDatabase();
        aliceId = saveUser("alice").getId();
        bobId = saveUser("bob").getId();
        carolId = saveUser("carol").getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");
        carolToken = jwt.issue(carolId, "carol");
        dmAliceBob = saveDmConversation(aliceId, bobId);

        when(storage.upload(anyString(), any(byte[].class), anyString()))
                .thenAnswer(invocation -> PUBLIC_BASE + invocation.getArgument(0));
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @AfterEach
    void tearDown() {
        cleanDatabase();
    }

    @Nested
    @DisplayName("POST /api/stickers/mine — tạo từ ảnh")
    class Create {

        @Test
        @DisplayName("Ảnh JPEG 2000×1000 hợp lệ → 200, sticker cá nhân 512×256, trừ 1 lượt, tải lên đúng 1 object")
        void shouldCreateSticker_whenImageIsValid() throws Exception {
            // FR-005, FR-008, FR-011
            upload(aliceToken, TestImages.solid(2000, 1000, Color.BLUE, "jpg"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.sticker.id").value(org.hamcrest.Matchers.startsWith("ps_")))
                    .andExpect(jsonPath("$.sticker.personal").value(true))
                    .andExpect(jsonPath("$.sticker.mime").value("image/jpeg"))
                    .andExpect(jsonPath("$.sticker.width").value(512))
                    .andExpect(jsonPath("$.sticker.height").value(256))
                    .andExpect(jsonPath("$.alreadyInCollection").value(false))
                    .andExpect(jsonPath("$.quota.activeCount").value(1))
                    .andExpect(jsonPath("$.quota.usedToday").value(1))
                    .andExpect(jsonPath("$.quota.maxActive").value(100))
                    .andExpect(jsonPath("$.quota.dailyLimit").value(30));

            verify(storage, times(1)).upload(matches(PERSONAL_OBJECT_KEY), any(byte[].class), eq("image/jpeg"));
        }

        @Test
        @DisplayName("Tạo lại cùng ảnh (gửi lặp do mạng) → 200 alreadyInCollection, không trừ lượt, không tải lên lần 2")
        void shouldReturnExisting_whenSameImageUploadedAgain() throws Exception {
            // FR-013: tạo lặp chỉ ra 1 sticker, trừ 1 lượt
            byte[] photo = TestImages.solid(900, 600, Color.PINK, "jpg");
            String firstId = stickerIdOf(upload(aliceToken, photo).andExpect(status().isOk()));

            upload(aliceToken, photo)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.alreadyInCollection").value(true))
                    .andExpect(jsonPath("$.sticker.id").value(firstId))
                    .andExpect(jsonPath("$.quota.usedToday").value(1));

            verify(storage, times(1)).upload(anyString(), any(byte[].class), anyString());
        }

        @Test
        @DisplayName("Hai người tải cùng một ảnh → mỗi người một sticker, kho chỉ giữ 1 file")
        void shouldShareOneImage_whenTwoUsersUploadSameContent() throws Exception {
            // FR-037, SC-005
            byte[] photo = TestImages.solid(700, 700, Color.CYAN, "jpg");

            String aliceSticker = stickerIdOf(upload(aliceToken, photo).andExpect(status().isOk()));
            String bobSticker = stickerIdOf(upload(bobToken, photo).andExpect(status().isOk()));

            assertThat(aliceSticker).isNotEqualTo(bobSticker);
            assertThat(imageRepo.count()).isEqualTo(1);
            verify(storage, times(1)).upload(anyString(), any(byte[].class), anyString());
        }

        @Test
        @DisplayName("PNG nền trong suốt → lưu PNG")
        void shouldStorePng_whenImageHasTransparency() throws Exception {
            upload(aliceToken, TestImages.transparentPng(300, 300))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.sticker.mime").value("image/png"));
        }

        @Test
        @DisplayName("File 6MB → 413 STICKER_FILE_TOO_LARGE, không trừ lượt")
        void shouldReject_whenFileExceedsFiveMegabytes() throws Exception {
            // FR-014
            upload(aliceToken, new byte[6 * 1024 * 1024])
                    .andExpect(status().isPayloadTooLarge())
                    .andExpect(jsonPath("$.error").value("STICKER_FILE_TOO_LARGE"));

            assertThat(usedToday(aliceId)).isZero();
        }

        @Test
        @DisplayName("PDF đổi tên .png → 400 STICKER_UNSUPPORTED_FORMAT")
        void shouldReject_whenContentIsNotAnImage() throws Exception {
            upload(aliceToken, "%PDF-1.4 giả làm ảnh".getBytes())
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("STICKER_UNSUPPORTED_FORMAT"));
        }

        @Test
        @DisplayName("Ảnh bom khai 16000×16000 → 400 STICKER_IMAGE_TOO_LARGE, không tải gì lên kho")
        void shouldRejectImageBomb_beforeDecoding() throws Exception {
            // FR-015, SC-007
            upload(aliceToken, TestImages.pngHeaderOnly(16_000, 16_000))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("STICKER_IMAGE_TOO_LARGE"));

            verify(storage, never()).upload(anyString(), any(byte[].class), anyString());
        }

        @Test
        @DisplayName("Kho lưu trữ lỗi khi tải lên → 5xx, không có sticker, không trừ lượt")
        void shouldRollback_whenStorageUploadFails() throws Exception {
            // FR-012: thất bại không để lại sticker hỏng, không trừ lượt
            doThrow(new RuntimeException("MinIO không phản hồi"))
                    .when(storage).upload(anyString(), any(byte[].class), anyString());

            upload(aliceToken, TestImages.solid(400, 400, Color.GRAY, "jpg"))
                    .andExpect(status().is5xxServerError());

            assertThat(stickerRepo.countActivePersonal(aliceId)).isZero();
            assertThat(imageRepo.count()).isZero();
            assertThat(usedToday(aliceId)).isZero();
        }

        @Test
        @DisplayName("Thiếu JWT → 401")
        void shouldReturn401_whenTokenMissing() throws Exception {
            mvc.perform(multipart("/api/stickers/mine").file(imageFile(TestImages.solid(10, 10, Color.RED, "jpg"))))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("GET /api/stickers/mine — danh sách + hạn mức")
    class ListMine {

        @Test
        @DisplayName("Trả sticker đang có của chính mình, mới nhất trước; không lẫn của người khác hay sticker đã ẩn")
        void shouldListOwnActiveStickers_newestFirst() throws Exception {
            // FR-002
            String older = stickerIdOf(upload(aliceToken, TestImages.solid(300, 300, Color.RED, "jpg")));
            String hidden = stickerIdOf(upload(aliceToken, TestImages.solid(300, 300, Color.GREEN, "jpg")));
            String newest = stickerIdOf(upload(aliceToken, TestImages.solid(300, 300, Color.BLUE, "jpg")));
            upload(bobToken, TestImages.solid(300, 300, Color.YELLOW, "jpg"));
            markSent(hidden);
            mvc.perform(delete("/api/stickers/mine/" + hidden).header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isNoContent());

            mvc.perform(get("/api/stickers/mine").header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].id").value(newest))
                    .andExpect(jsonPath("$.items[1].id").value(older))
                    .andExpect(jsonPath("$.quota.activeCount").value(2))
                    .andExpect(jsonPath("$.quota.usedToday").value(3));
        }

        @Test
        @DisplayName("Danh mục sticker hệ thống không bao giờ chứa sticker cá nhân")
        void shouldNeverExposePersonalStickers_inSystemCatalog() throws Exception {
            // FR-001 — DB test dùng chung có thể còn pack hệ thống của IT khác, nên không
            // giả định danh mục rỗng: duyệt từng pack và chắc rằng sticker cá nhân không lọt vào.
            String personal = stickerIdOf(upload(aliceToken, TestImages.solid(300, 300, Color.RED, "jpg")));

            JsonNode packs = json.readTree(mvc.perform(get("/api/stickers/packs")
                            .header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isOk())
                    .andReturn().getResponse().getContentAsString()).get("items");
            for (JsonNode pack : packs) {
                String detail = mvc.perform(get("/api/stickers/packs/" + pack.get("id").asText())
                                .header("Authorization", bearer(aliceToken)))
                        .andExpect(status().isOk())
                        .andReturn().getResponse().getContentAsString();
                assertThat(detail).as("pack %s", pack.get("id").asText()).doesNotContain(personal);
            }
        }

        @Test
        @DisplayName("Thiếu JWT → 401")
        void shouldReturn401_whenTokenMissing() throws Exception {
            mvc.perform(get("/api/stickers/mine")).andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("POST /api/stickers/mine/from-message — lưu từ tin sticker")
    class SaveFromMessage {

        @Test
        @DisplayName("Bob lưu sticker cá nhân Alice gửi → 200, dùng chung ảnh, không tải lên thêm")
        void shouldAddToCollection_sharingSourceImage() throws Exception {
            // FR-025, SC-005
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            var message = seedStickerMessage(dmAliceBob, aliceId, aliceSticker);

            String bobSticker = stickerIdOf(saveFromMessage(bobToken, message.getId())
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.alreadyInCollection").value(false))
                    .andExpect(jsonPath("$.sticker.personal").value(true))
                    .andExpect(jsonPath("$.quota.usedToday").value(1)));

            assertThat(bobSticker).isNotEqualTo(aliceSticker);
            assertThat(imageHashOf(bobSticker)).isEqualTo(imageHashOf(aliceSticker));
            verify(storage, times(1)).upload(anyString(), any(byte[].class), anyString());
        }

        @Test
        @DisplayName("Lưu lại lần 2 → alreadyInCollection, không trừ lượt")
        void shouldNotChargeTwice_whenSavingSameStickerAgain() throws Exception {
            // FR-028
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            var message = seedStickerMessage(dmAliceBob, aliceId, aliceSticker);
            saveFromMessage(bobToken, message.getId()).andExpect(status().isOk());

            saveFromMessage(bobToken, message.getId())
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.alreadyInCollection").value(true))
                    .andExpect(jsonPath("$.quota.usedToday").value(1));
        }

        @Test
        @DisplayName("Carol không ở trong cuộc trò chuyện → 404")
        void shouldReturn404_whenCallerIsNotMember() throws Exception {
            // FR-027
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            var message = seedStickerMessage(dmAliceBob, aliceId, aliceSticker);

            saveFromMessage(carolToken, message.getId()).andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Tin đã thu hồi → 404")
        void shouldReturn404_whenMessageRecalled() throws Exception {
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            var message = seedStickerMessage(dmAliceBob, aliceId, aliceSticker);
            jdbc.update("UPDATE messages SET recalled_at = now() WHERE id = ?", message.getId());

            saveFromMessage(bobToken, message.getId()).andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Tin Bob đã 'xoá ở phía tôi' → 404")
        void shouldReturn404_whenMessageHiddenForCaller() throws Exception {
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            var message = seedStickerMessage(dmAliceBob, aliceId, aliceSticker);
            hiddenRepo.save(new UserMessageHiddenEntity(bobId, message.getId(), Instant.now()));

            saveFromMessage(bobToken, message.getId()).andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Tin văn bản → 400 NOT_PERSONAL_STICKER")
        void shouldReject_whenMessageIsNotASticker() throws Exception {
            var text = messageRepo.save(new MessageEntity(newId("m_"), dmAliceBob.getId(), aliceId,
                    null, "text", "chào", Instant.now()));

            saveFromMessage(bobToken, text.getId())
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("NOT_PERSONAL_STICKER"));
        }

        @Test
        @DisplayName("Tin sticker hệ thống → 400 NOT_PERSONAL_STICKER")
        void shouldReject_whenMessageIsSystemSticker() throws Exception {
            var pack = packRepo.save(new StickerPackEntity("sp_it039", "it039", "IT 039",
                    "http://cdn/cover.png", 1, true, 1, Instant.now()));
            stickerRepo.save(new StickerEntity("st_it039", pack.getId(), 0,
                    "http://cdn/01.png", "image/png", 256, 256, Instant.now()));
            var message = seedStickerMessage(dmAliceBob, aliceId, "st_it039");

            saveFromMessage(bobToken, message.getId())
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("NOT_PERSONAL_STICKER"));
        }

        @Test
        @DisplayName("Alice lưu lại sticker chính mình đã xoá (từ tin cũ) → khôi phục, trừ 1 lượt")
        void shouldRestoreHiddenSticker_whenSavedAgainFromMessage() throws Exception {
            // FR-028: khôi phục chứ không sinh bản trùng
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            var message = seedStickerMessage(dmAliceBob, aliceId, aliceSticker);
            markSent(aliceSticker);
            mvc.perform(delete("/api/stickers/mine/" + aliceSticker).header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isNoContent());

            saveFromMessage(aliceToken, message.getId())
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.alreadyInCollection").value(false))
                    .andExpect(jsonPath("$.sticker.id").value(aliceSticker))
                    .andExpect(jsonPath("$.quota.activeCount").value(1))
                    .andExpect(jsonPath("$.quota.usedToday").value(2));
        }
    }

    @Nested
    @DisplayName("DELETE /api/stickers/mine/{id} — xoá khỏi bộ sưu tập")
    class Delete {

        @Test
        @DisplayName("Sticker đã gửi → 204, chỉ ẩn; lịch sử tin của Bob vẫn trả đủ ảnh sticker")
        void shouldHideOnly_whenStickerWasSent() throws Exception {
            // FR-034, SC-003
            String sticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            seedStickerMessage(dmAliceBob, aliceId, sticker);
            markSent(sticker);

            mvc.perform(delete("/api/stickers/mine/" + sticker).header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isNoContent());

            assertThat(stickerRepo.findById(sticker)).get()
                    .satisfies(found -> assertThat(found.isHidden()).isTrue());
            mvc.perform(get("/api/chat/dm/" + aliceId + "/messages").header("Authorization", bearer(bobToken)))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].sticker.id").value(sticker))
                    .andExpect(jsonPath("$.items[0].sticker.url").value(org.hamcrest.Matchers.startsWith(PUBLIC_BASE)));
            verify(storage, never()).delete(anyString());
        }

        @Test
        @DisplayName("Sticker chưa gửi, không ai dùng chung → 204, xoá dòng + ảnh + object trên kho")
        void shouldDeleteRowAndFile_whenNeverSentAndNotShared() throws Exception {
            // FR-035, SC-006
            String sticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            String hash = imageHashOf(sticker);

            mvc.perform(delete("/api/stickers/mine/" + sticker).header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isNoContent());

            assertThat(stickerRepo.findById(sticker)).isEmpty();
            assertThat(imageRepo.findById(hash)).isEmpty();
            verify(storage, times(1)).delete(matches(PERSONAL_OBJECT_KEY));
        }

        @Test
        @DisplayName("Sticker chưa gửi nhưng Bob dùng chung ảnh → xoá dòng của Alice, giữ ảnh cho Bob")
        void shouldKeepFile_whenAnotherUserSharesTheImage() throws Exception {
            // FR-035, FR-036
            byte[] photo = TestImages.solid(500, 500, Color.ORANGE, "jpg");
            String aliceSticker = stickerIdOf(upload(aliceToken, photo));
            String bobSticker = stickerIdOf(upload(bobToken, photo));

            mvc.perform(delete("/api/stickers/mine/" + aliceSticker).header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isNoContent());

            assertThat(stickerRepo.findById(aliceSticker)).isEmpty();
            assertThat(imageRepo.findById(imageHashOf(bobSticker))).isPresent();
            verify(storage, never()).delete(anyString());
        }

        @Test
        @DisplayName("Xoá sticker của người khác → 404, sticker không bị đụng tới")
        void shouldReturn404_whenStickerBelongsToSomeoneElse() throws Exception {
            String aliceSticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));

            mvc.perform(delete("/api/stickers/mine/" + aliceSticker).header("Authorization", bearer(bobToken)))
                    .andExpect(status().isNotFound());

            assertThat(stickerRepo.findById(aliceSticker)).isPresent();
        }

        @Test
        @DisplayName("Xoá lần 2 một sticker đã ẩn → 204 (idempotent)")
        void shouldBeIdempotent_whenDeletingTwice() throws Exception {
            String sticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            markSent(sticker);

            for (int attempt = 0; attempt < 2; attempt++) {
                mvc.perform(delete("/api/stickers/mine/" + sticker).header("Authorization", bearer(aliceToken)))
                        .andExpect(status().isNoContent());
            }
        }

        @Test
        @DisplayName("Sau khi xoá, chủ gửi sticker đó → 400 STICKER_DELETED")
        void shouldRejectSend_afterStickerDeleted() throws Exception {
            // FR-030
            String sticker = stickerIdOf(upload(aliceToken, TestImages.solid(500, 500, Color.ORANGE, "jpg")));
            markSent(sticker);
            mvc.perform(delete("/api/stickers/mine/" + sticker).header("Authorization", bearer(aliceToken)))
                    .andExpect(status().isNoContent());

            mvc.perform(post("/api/chat/dm/" + bobId + "/messages")
                            .header("Authorization", bearer(aliceToken))
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of("stickerId", sticker, "clientMessageId", "cm-del-1"))))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("STICKER_DELETED"));
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helper
    // ─────────────────────────────────────────────────────────────────────

    private void cleanDatabase() {
        hiddenRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        jdbc.update("DELETE FROM stickers WHERE owner_user_id IS NOT NULL OR id = 'st_it039'");
        jdbc.update("DELETE FROM sticker_packs WHERE id = 'sp_it039'");
        jdbc.update("DELETE FROM sticker_images");
        jdbc.update("DELETE FROM personal_sticker_daily_usage");
        userJpa.deleteAll();
    }

    private ResultActions upload(String token, byte[] bytes) throws Exception {
        return mvc.perform(multipart("/api/stickers/mine").file(imageFile(bytes))
                .header("Authorization", bearer(token)));
    }

    private ResultActions saveFromMessage(String token, String messageId) throws Exception {
        return mvc.perform(post("/api/stickers/mine/from-message")
                .header("Authorization", bearer(token))
                .contentType(MediaType.APPLICATION_JSON)
                .content(json.writeValueAsString(Map.of("messageId", messageId))));
    }

    private static MockMultipartFile imageFile(byte[] bytes) {
        return new MockMultipartFile("file", "sticker.png", "image/png", bytes);
    }

    private String stickerIdOf(ResultActions result) throws Exception {
        JsonNode body = json.readTree(result.andReturn().getResponse().getContentAsString());
        return body.get("sticker").get("id").asText();
    }

    private String imageHashOf(String stickerId) {
        return stickerRepo.findById(stickerId).map(StickerEntity::getImageHash).orElseThrow();
    }

    /** Giả lập "đã từng gửi" như MessageService.persist đánh dấu. */
    private void markSent(String stickerId) {
        jdbc.update("UPDATE stickers SET first_sent_at = now() WHERE id = ?", stickerId);
    }

    private int usedToday(String userId) {
        Integer used = jdbc.query(
                "SELECT used_count FROM personal_sticker_daily_usage WHERE user_id = ?",
                rs -> rs.next() ? rs.getInt(1) : 0, userId);
        return used == null ? 0 : used;
    }

    private MessageEntity seedStickerMessage(ConversationEntity conversation, String senderId, String stickerId) {
        var message = new MessageEntity(newId("m_"), conversation.getId(), senderId,
                null, "sticker", null, Instant.now());
        message.setStickerId(stickerId);
        return messageRepo.save(message);
    }

    private UserEntity saveUser(String username) {
        return userJpa.save(new UserEntity(newId("u_"), username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                username, Instant.now()));
    }

    private ConversationEntity saveDmConversation(String first, String second) {
        var sorted = first.compareTo(second) <= 0 ? first + "_" + second : second + "_" + first;
        var conversation = conversationRepo.save(new ConversationEntity(
                newId("c_"), "dm", sorted, null, first, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conversation.getId(), first, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conversation.getId(), second, "member", Instant.now()));
        return conversation;
    }

    private static String newId(String prefix) {
        return prefix + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }

    private static String bearer(String token) {
        return "Bearer " + token;
    }
}
