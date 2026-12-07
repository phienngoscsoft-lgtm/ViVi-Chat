package com.example.chat.chat.room.settings;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.AttachmentEntity;
import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.common.UlidCreator;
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
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 029 US4 — Thành viên mới không đọc được chuyện cũ.
 *
 * <p>Mỗi lối đọc một test riêng: chặn hàng tin mà quên tìm kiếm là coi như chưa
 * làm. Bố cục dữ liệu chung cho mọi test: hai tin CŨ (trước khi người mới tham
 * gia) và một tin MỚI (sau đó).
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomHistoryVisibilityIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private AppJwtService jwt;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private RoomSettingsRepository settingsRepo;
    @Autowired private AttachmentRepository attachmentRepo;
    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private static final String OLD_TEXT = "chuyện cũ trước khi bạn vào";
    private static final String NEW_TEXT = "chuyện mới sau khi bạn vào";

    private UserEntity admin;
    private UserEntity veteran;
    private UserEntity newcomer;
    private String adminToken;
    private String veteranToken;
    private String newcomerToken;
    private String roomId;
    private Instant joinMoment;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        when(storageClient.presignGet(anyString(), any()))
                .thenAnswer(inv -> "http://storage.test/" + inv.getArgument(0) + "?X-Amz-Signature=test");

        settingsRepo.deleteAll();
        messageRepo.deleteAll();
        attachmentRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        admin = saveUser("admin029h", "Trưởng nhóm");
        veteran = saveUser("veteran029h", "Thành viên cũ");
        newcomer = saveUser("newcomer029h", "Thành viên mới");
        adminToken = jwt.issue(admin.getId(), admin.getUsername());
        veteranToken = jwt.issue(veteran.getId(), veteran.getUsername());
        newcomerToken = jwt.issue(newcomer.getId(), newcomer.getUsername());

        // Trục thời gian nén trong 20 phút, KHÔNG phải nhiều ngày: `jdbcFindById`
        // suy thời điểm từ ULID trong id và chỉ tra trong cửa sổ ±30 phút quanh
        // đó, nên tin có created_at lùi xa vài ngày sẽ "biến mất" ở mọi đường tra
        // theo id — hỏng vì hạ tầng chứ không phải vì tính năng đang thử.
        Instant roomCreatedAt = Instant.now().minus(20, ChronoUnit.MINUTES);
        joinMoment = Instant.now().minus(5, ChronoUnit.MINUTES);
        roomId = saveRoom(roomCreatedAt);
        saveMessage(admin.getId(), OLD_TEXT, roomCreatedAt.plus(1, ChronoUnit.MINUTES));
        saveMessage(admin.getId(), "tin cũ thứ hai", roomCreatedAt.plus(2, ChronoUnit.MINUTES));
        saveMessage(admin.getId(), NEW_TEXT, Instant.now().minus(1, ChronoUnit.MINUTES));
        lockHistory();
    }

    @Nested
    @DisplayName("Bảy lối đọc phải cùng chặn theo mốc tham gia")
    class EveryReadPath {

        @Test
        @DisplayName("Hàng tin — thành viên mới chỉ thấy tin phát sinh sau lúc họ vào")
        void history_newcomerSeesOnlyMessagesAfterJoin() throws Exception {
            var texts = historyTextsOf(newcomerToken);

            assertThat(texts).contains(NEW_TEXT);
            assertThat(texts).as("tin trước mốc tham gia phải biến mất").doesNotContain(OLD_TEXT);
        }

        @Test
        @DisplayName("Hàng tin — thành viên cũ vẫn thấy đủ lịch sử")
        void history_veteranStillSeesEverything() throws Exception {
            assertThat(historyTextsOf(veteranToken)).contains(OLD_TEXT, NEW_TEXT);
        }

        /*
         * Tìm kiếm tin nhắn hiện CHỈ có endpoint cho hội thoại 1-1
         * (`GET /api/chat/dm/{peerId}/search`) — chưa có đường tìm trong nhóm,
         * nên nó chưa phải một lối rò thật. `MessageSearchService` vẫn đã được
         * gắn sàn thời gian để ngày mở tìm kiếm cho nhóm thì không phải nhớ lại
         * chuyện này; test tương ứng sẽ viết cùng lúc với endpoint đó.
         */

        @Test
        @DisplayName("Bản xem trước ở danh sách hội thoại — không lộ tin cũ cho thành viên mới")
        void conversationPreview_hidesOldMessages() throws Exception {
            // given — chỉ còn tin cũ trong nhóm (xoá tin mới đi)
            deleteMessagesAfter(joinMoment);

            var body = mvc.perform(get("/api/conversations")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse()
                    .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            assertThat(body)
                    .as("bản xem trước là lối rò dễ quên nhất vì nó không nằm trong màn chat")
                    .doesNotContain(OLD_TEXT);
        }

        @Test
        @DisplayName("Danh sách ghim — tin cũ đã ghim không hiện với thành viên mới")
        void pinList_hidesOldPinnedMessage() throws Exception {
            String oldMessageId = idOfMessageWithText(OLD_TEXT);
            unlockHistory();
            mvc.perform(put("/api/chat/messages/" + oldMessageId + "/pin")
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk());
            lockHistory();

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items").isEmpty());

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + veteranToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items[0].message.id").value(oldMessageId));
        }

        @Test
        @DisplayName("Nhảy tới tin — thành viên mới mở bookmark trỏ vào tin cũ → 404")
        void jumpTo_oldMessage_returns404ForNewcomer() throws Exception {
            String oldMessageId = idOfMessageWithText(OLD_TEXT);

            mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .param("until", oldMessageId)
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Trích dẫn trả lời — tin mới trả lời tin cũ không mang theo nguyên văn nội dung cũ")
        void replyQuote_ofOldMessage_isStrippedForNewcomer() throws Exception {
            // given — admin trả lời một tin cũ, tin trả lời nằm SAU mốc tham gia
            String oldMessageId = idOfMessageWithText(OLD_TEXT);
            var reply = new MessageEntity(
                    "m_" + UlidCreator.nextUlid(), roomId, admin.getId(), null,
                    MessageContentType.TEXT, "trả lời chuyện cũ", Instant.now());
            reply.setReplyToMessageId(oldMessageId);
            reply.setReplyToSnippet(OLD_TEXT);
            reply.setReplyToSenderName("Trưởng nhóm");
            messageRepo.jdbcSave(reply);

            var body = mvc.perform(get("/api/rooms/" + roomId + "/messages")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isOk())
                    .andReturn().getResponse()
                    .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);

            assertThat(body)
                    .as("trích đoạn được chụp lúc gửi nên nó rò nội dung cũ qua một tin hợp lệ")
                    .doesNotContain(OLD_TEXT);
        }

        // FR-020a — phát sinh từ stage clarify: giới hạn áp cho cả bảng tin.
        @Test
        @DisplayName("Bảng tin — ghi chú tạo trước mốc tham gia không hiện với thành viên mới")
        void noteBoard_hidesNotesCreatedBeforeJoin() throws Exception {
            unlockHistory();
            mvc.perform(post("/api/notes")
                            .header("Authorization", "Bearer " + adminToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(json.writeValueAsString(Map.of(
                                    "conversationId", roomId,
                                    "content", "ghi chú cũ"))))
                    .andExpect(status().isOk());
            backdateNotesTo(joinMoment.minus(1, ChronoUnit.MINUTES));
            lockHistory();

            mvc.perform(get("/api/notes").param("conversationId", roomId)
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$").isEmpty());

            mvc.perform(get("/api/notes").param("conversationId", roomId)
                            .header("Authorization", "Bearer " + veteranToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$[0].content").value("ghi chú cũ"));
        }
    }

    /*
     * SC-007: "không truy cập được nội dung cũ qua BẤT KỲ đường nào". Ba lối dưới
     * đây không đọc hàng tin nhưng vẫn trả ra nội dung của nó — kho ảnh kèm link
     * đã ký, cấp lại link tải, và chép tin sang hội thoại khác.
     */
    @Nested
    @DisplayName("Lối ngoài hàng tin cũng phải chặn theo mốc tham gia")
    class PathsOutsideHistory {

        @Test
        @DisplayName("Kho ảnh — thành viên mới chỉ thấy ảnh gửi sau lúc họ vào")
        void mediaGallery_newcomerSeesOnlyMediaAfterJoin() throws Exception {
            // given — một ảnh trước mốc tham gia, một ảnh sau
            String oldImageMessageId = saveImageMessage(
                    newAttachment(), joinMoment.minus(2, ChronoUnit.MINUTES));
            String newImageMessageId = saveImageMessage(newAttachment(), Instant.now());

            // when
            var newcomerItems = mediaMessageIdsOf(newcomerToken);

            // then
            assertThat(newcomerItems).contains(newImageMessageId);
            assertThat(newcomerItems).as("ảnh cũ lộ ra ở kho = lộ nội dung cũ kèm link tải")
                    .doesNotContain(oldImageMessageId);
        }

        @Test
        @DisplayName("Kho ảnh — thành viên cũ vẫn thấy đủ ảnh")
        void mediaGallery_veteranStillSeesEverything() throws Exception {
            String oldImageMessageId = saveImageMessage(
                    newAttachment(), joinMoment.minus(2, ChronoUnit.MINUTES));

            assertThat(mediaMessageIdsOf(veteranToken)).contains(oldImageMessageId);
        }

        @Test
        @DisplayName("Bộ đếm panel thông tin — thành viên mới không đếm ảnh của phần lịch sử bị che")
        void infoCounters_newcomerCountsOnlyMediaAfterJoin() throws Exception {
            // given — một ảnh trước mốc tham gia, một ảnh sau
            saveImageMessage(newAttachment(), joinMoment.minus(2, ChronoUnit.MINUTES));
            saveImageMessage(newAttachment(), Instant.now());

            // when / then — đếm cả ảnh cũ thì panel hiện "Xem tất cả" rồi mở ra
            // kho rỗng, và lộ số lượng nội dung người mới không được xem
            mvc.perform(get("/api/conversations/" + roomId + "/info")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mediaCount").value(1));
        }

        @Test
        @DisplayName("Bộ đếm panel thông tin — thành viên cũ vẫn đếm đủ ảnh")
        void infoCounters_veteranCountsEverything() throws Exception {
            saveImageMessage(newAttachment(), joinMoment.minus(2, ChronoUnit.MINUTES));
            saveImageMessage(newAttachment(), Instant.now());

            mvc.perform(get("/api/conversations/" + roomId + "/info")
                            .header("Authorization", "Bearer " + veteranToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mediaCount").value(2));
        }

        @Test
        @DisplayName("Link tải — tệp chỉ nằm trong tin cũ → thành viên mới nhận 403")
        void attachmentUrl_fileOnlyInOldMessage_returns403ForNewcomer() throws Exception {
            String attachmentId = newAttachment();
            saveImageMessage(attachmentId, joinMoment.minus(2, ChronoUnit.MINUTES));

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isForbidden());

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + veteranToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Link tải — tệp cũ được gửi lại sau mốc tham gia → thành viên mới tải được")
        void attachmentUrl_fileAlsoInNewMessage_returns200ForNewcomer() throws Exception {
            // given — cùng một attachment xuất hiện ở tin cũ VÀ tin mới (chuyển
            // tiếp dùng chung attachment): chỉ cần một tin người xem được thấy.
            String attachmentId = newAttachment();
            saveImageMessage(attachmentId, joinMoment.minus(2, ChronoUnit.MINUTES));
            saveImageMessage(attachmentId, Instant.now());

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + newcomerToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.url").isNotEmpty());
        }

        @Test
        @DisplayName("Chuyển tiếp — tin cũ (biết id) → 404 như tin không tồn tại, không tạo tin nào")
        void forward_oldMessage_returns404AndCreatesNothing() throws Exception {
            // given
            String oldMessageId = idOfMessageWithText(OLD_TEXT);
            String destinationRoomId = destinationRoomWith(newcomer);

            // when / then
            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + newcomerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(forwardBody(oldMessageId, destinationRoomId)))
                    .andExpect(status().isNotFound());

            assertThat(messageRepo.jdbcFindHistoryHead(destinationRoomId, admin.getId(), null, 10))
                    .as("tin cũ không được chép sang nhóm khác").isEmpty();
        }

        @Test
        @DisplayName("Chuyển tiếp — tin mới vẫn chuyển tiếp được bình thường")
        void forward_newMessage_returns200() throws Exception {
            String newMessageId = idOfMessageWithText(NEW_TEXT);
            String destinationRoomId = destinationRoomWith(newcomer);

            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + newcomerToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(forwardBody(newMessageId, destinationRoomId)))
                    .andExpect(status().isOk());
        }

        @Test
        // Rà soát DB 2026-09-26: tìm kiếm toàn cục là lối rò bị sót — nó quét mọi
        // hội thoại một lúc nên không đi qua RoomHistoryVisibility ở tầng Java.
        @DisplayName("Tìm kiếm toàn cục — thành viên mới không tìm ra tin cũ")
        void globalSearch_newcomerCannotFindOldMessages() throws Exception {
            var snippets = globalSearchSnippetsOf(newcomerToken, "chuyện");

            assertThat(snippets).contains(NEW_TEXT);
            assertThat(snippets).as("tìm kiếm không được lộ phần lịch sử bị che").doesNotContain(OLD_TEXT);
        }

        @Test
        @DisplayName("Tìm kiếm toàn cục — thành viên cũ vẫn tìm ra đủ lịch sử")
        void globalSearch_veteranFindsEverything() throws Exception {
            assertThat(globalSearchSnippetsOf(veteranToken, "chuyện")).contains(OLD_TEXT, NEW_TEXT);
        }
    }

    /*
     * Mốc "xoá lịch sử phía tôi" cộng hưởng với mốc tham gia (xem RoomHistoryVisibility).
     * Rà soát DB 2026-09-26: link tải tệp và chuyển tiếp chỉ áp mốc tham gia, nên
     * người đã xoá lịch sử vẫn tải được tệp / chép được tin trong phần đã xoá nếu
     * còn giữ id. Thành viên cũ không bị mốc tham gia chặn — chỉ còn mốc xoá lịch sử.
     */
    @Nested
    @DisplayName("Xoá lịch sử phía tôi cũng chặn các lối đọc theo id")
    class ClearedHistory {

        @BeforeEach
        void veteranClearsHistoryAtJoinMoment() {
            var veteranMembership = memberRepo.findById(
                    new ConversationMemberEntity.Key(roomId, veteran.getId())).orElseThrow();
            veteranMembership.setHistoryClearedAt(joinMoment);
            memberRepo.save(veteranMembership);
        }

        @Test
        @DisplayName("Link tải — tệp chỉ nằm trong phần lịch sử đã xoá → 403")
        void attachmentUrl_fileOnlyInClearedHistory_returns403() throws Exception {
            String attachmentId = newAttachment();
            saveImageMessage(attachmentId, joinMoment.minus(2, ChronoUnit.MINUTES));

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + veteranToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Link tải — tệp gửi sau lúc xoá lịch sử → vẫn tải được")
        void attachmentUrl_fileSentAfterClearing_returns200() throws Exception {
            String attachmentId = newAttachment();
            saveImageMessage(attachmentId, Instant.now());

            mvc.perform(get("/api/attachments/" + attachmentId + "/url")
                            .header("Authorization", "Bearer " + veteranToken))
                    .andExpect(status().isOk());
        }

        @Test
        @DisplayName("Chuyển tiếp — tin trong phần lịch sử đã xoá (biết id) → 404, không tạo tin nào")
        void forward_messageInClearedHistory_returns404AndCreatesNothing() throws Exception {
            // given
            String clearedMessageId = idOfMessageWithText(OLD_TEXT);
            String destinationRoomId = destinationRoomWith(veteran);

            // when / then
            mvc.perform(post("/api/chat/messages/forward")
                            .header("Authorization", "Bearer " + veteranToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content(forwardBody(clearedMessageId, destinationRoomId)))
                    .andExpect(status().isNotFound());

            assertThat(messageRepo.jdbcFindHistoryHead(destinationRoomId, admin.getId(), null, 10))
                    .as("tin đã xoá phía mình không được chép sang nhóm khác").isEmpty();
        }
    }

    @Nested
    @DisplayName("Giới hạn đánh giá tại thời điểm đọc")
    class EvaluatedAtReadTime {

        // FR-019: không đóng băng lúc tham gia.
        @Test
        @DisplayName("Bật lại cờ → thành viên mới đọc được toàn bộ lịch sử ngay")
        void history_afterFlagOn_newcomerSeesEverything() throws Exception {
            assertThat(historyTextsOf(newcomerToken)).doesNotContain(OLD_TEXT);

            unlockHistory();

            assertThat(historyTextsOf(newcomerToken)).contains(OLD_TEXT, NEW_TEXT);
        }

        // US4 kịch bản 4.
        @Test
        @DisplayName("Người rời nhóm rồi vào lại chỉ thấy từ lần tham gia GẦN NHẤT")
        void history_afterRejoin_usesLatestJoinMoment() throws Exception {
            // given — thành viên cũ rời rồi vào lại ngay bây giờ
            var key = new ConversationMemberEntity.Key(roomId, veteran.getId());
            memberRepo.deleteById(key);
            memberRepo.save(new ConversationMemberEntity(
                    roomId, veteran.getId(), ConversationMemberEntity.ROLE_MEMBER, Instant.now()));

            // when / then — mốc mới nằm sau cả tin "mới", nên không còn thấy gì
            assertThat(historyTextsOf(veteranToken)).doesNotContain(OLD_TEXT, NEW_TEXT);
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Helpers
    // ─────────────────────────────────────────────────────────────────────

    private List<String> historyTextsOf(String token) throws Exception {
        var body = mvc.perform(get("/api/rooms/" + roomId + "/messages")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse()
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        var texts = new java.util.ArrayList<String>();
        json.readTree(body).forEach(node -> texts.add(node.path("text").asText("")));
        return texts;
    }

    private List<String> globalSearchSnippetsOf(String token, String query) throws Exception {
        var body = mvc.perform(get("/api/search")
                        .param("q", query)
                        .param("scope", "messages")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse()
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        var snippets = new java.util.ArrayList<String>();
        json.readTree(body).path("messages").forEach(node -> snippets.add(node.path("snippet").asText("")));
        return snippets;
    }

    private java.util.Set<String> mediaMessageIdsOf(String token) throws Exception {
        var body = mvc.perform(get("/api/conversations/" + roomId + "/media")
                        .header("Authorization", "Bearer " + token))
                .andExpect(status().isOk())
                .andReturn().getResponse()
                .getContentAsString(java.nio.charset.StandardCharsets.UTF_8);
        var ids = new java.util.HashSet<String>();
        json.readTree(body).path("items").forEach(node -> ids.add(node.path("messageId").asText()));
        return ids;
    }

    private String newAttachment() {
        String id = "att_" + UlidCreator.nextUlid();
        var attachment = new AttachmentEntity(id, admin.getId(), "img/" + id + ".png", "image/png",
                12, "anh.png", 1, 1, null, true, Instant.now());
        attachment.setStatus(AttachmentEntity.Status.ATTACHED);
        attachmentRepo.save(attachment);
        return id;
    }

    private String saveImageMessage(String attachmentId, Instant createdAt) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), roomId, admin.getId(), null,
                MessageContentType.IMAGE, "", createdAt);
        message.setAttachmentId(attachmentId);
        message.setAttachmentObjectKey("img/" + attachmentId + ".png");
        message.setAttachmentMime("image/png");
        message.setAttachmentSize(12L);
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    /** Nhóm đích cho chuyển tiếp — người chuyển tiếp là thành viên và được gửi tin. */
    private String destinationRoomWith(UserEntity forwarder) {
        var id = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        conversationRepo.save(new ConversationEntity(
                id, ConversationEntity.TYPE_ROOM, null, "Nhóm đích", admin.getId(), Instant.now()));
        memberRepo.save(new ConversationMemberEntity(
                id, admin.getId(), ConversationMemberEntity.ROLE_ADMIN, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(
                id, forwarder.getId(), ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        settingsRepo.save(new RoomSettingsEntity(id));
        return id;
    }

    private String forwardBody(String messageId, String destinationRoomId) throws Exception {
        return json.writeValueAsString(Map.of(
                "messageIds", List.of(messageId),
                "recipientUserIds", List.of(),
                "recipientRoomIds", List.of(destinationRoomId),
                "clientBatchId", UUID.randomUUID().toString()));
    }

    private String idOfMessageWithText(String text) {
        return messageRepo.jdbcFindHistoryHead(roomId, admin.getId(), null, 100).stream()
                .filter(m -> text.equals(m.getText()))
                .findFirst()
                .orElseThrow(() -> new AssertionError("Không tìm thấy tin: " + text))
                .getId();
    }

    private void lockHistory() {
        var settings = settingsRepo.findById(roomId).orElseGet(() -> new RoomSettingsEntity(roomId));
        settings.setAllowNewMemberReadHistory(false);
        settingsRepo.save(settings);
    }

    private void unlockHistory() {
        var settings = settingsRepo.findById(roomId).orElseGet(() -> new RoomSettingsEntity(roomId));
        settings.setAllowNewMemberReadHistory(true);
        settingsRepo.save(settings);
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    /**
     * {@code joined_at} do CSDL sinh lúc INSERT nên phải sửa bằng SQL sau đó —
     * đây chính là cột mà cả tính năng dựa vào, không mock được.
     */
    private String saveRoom(Instant createdAt) {
        var id = "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        conversationRepo.save(new ConversationEntity(
                id, ConversationEntity.TYPE_ROOM, null, "Nhóm 029", admin.getId(), createdAt));
        memberRepo.save(new ConversationMemberEntity(
                id, admin.getId(), ConversationMemberEntity.ROLE_ADMIN, createdAt));
        memberRepo.save(new ConversationMemberEntity(
                id, veteran.getId(), ConversationMemberEntity.ROLE_MEMBER, createdAt));
        memberRepo.save(new ConversationMemberEntity(
                id, newcomer.getId(), ConversationMemberEntity.ROLE_MEMBER, Instant.now()));
        settingsRepo.save(new RoomSettingsEntity(id));
        memberRepo.flush();

        backdateJoinedAt(id, admin.getId(), createdAt);
        backdateJoinedAt(id, veteran.getId(), createdAt);
        backdateJoinedAt(id, newcomer.getId(), Instant.now().minus(5, ChronoUnit.MINUTES));
        return id;
    }

    // JdbcTemplate chứ không phải EntityManager: @Transactional trên method của
    // chính lớp test không có tác dụng (self-invocation, không qua proxy Spring).
    @Autowired private org.springframework.jdbc.core.JdbcTemplate jdbc;

    private void backdateJoinedAt(String conversationId, String userId, Instant at) {
        jdbc.update("update conversation_members set joined_at = ? "
                        + "where conversation_id = ? and user_id = ?",
                java.sql.Timestamp.from(at), conversationId, userId);
    }

    private void backdateNotesTo(Instant at) {
        jdbc.update("update notes set created_at = ? where conversation_id = ?",
                java.sql.Timestamp.from(at), roomId);
    }

    private void deleteMessagesAfter(Instant at) {
        jdbc.update("delete from messages where conversation_id = ? and created_at > ?",
                roomId, java.sql.Timestamp.from(at));
    }

    private void saveMessage(String senderId, String text, Instant createdAt) {
        messageRepo.jdbcSave(new MessageEntity(
                "m_" + UlidCreator.nextUlid(), roomId, senderId, null,
                MessageContentType.TEXT, text, createdAt));
    }
}
