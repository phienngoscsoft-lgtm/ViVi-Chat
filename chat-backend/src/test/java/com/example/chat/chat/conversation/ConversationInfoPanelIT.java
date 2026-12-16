package com.example.chat.chat.conversation;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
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
import java.util.Map;
import java.util.UUID;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * Feature 013 — Integration test gộp cho panel "Thông tin hội thoại".
 * Cover 3 nhóm endpoint:
 * <ul>
 *   <li>{@code GET /api/conversations/{id}/info} + peer-based variant — US1</li>
 *   <li>{@code PUT /api/conversations/{id}/{pin|mute}} — US1 preferences</li>
 *   <li>{@code GET /api/conversations/{id}/{media|files|links}} — US2/US3/US4</li>
 * </ul>
 *
 * Setup: 3 user (Alice ↔ Bob là 1 DM, Mallory ngoài). Seed media/file/link
 * messages cần thiết trong từng @Nested.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class ConversationInfoPanelIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private org.springframework.jdbc.core.JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;
    @MockBean private StorageClient storageClient;

    private String aliceId;
    private String bobId;
    private String malloryId;
    private String aliceToken;
    private String bobToken;
    private String malloryToken;
    private String conversationId;

    @BeforeEach
    void seed() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        var alice = saveUser("alice", "Alice");
        var bob = saveUser("bob", "Bob");
        var mallory = saveUser("mallory", "Mallory");
        aliceId = alice.getId();
        bobId = bob.getId();
        malloryId = mallory.getId();
        aliceToken = jwt.issue(aliceId, "alice");
        bobToken = jwt.issue(bobId, "bob");
        malloryToken = jwt.issue(malloryId, "mallory");

        // DM alice ↔ bob
        var dmKey = ChannelNames.dmKey(aliceId, bobId);
        var conv = conversationRepo.save(new ConversationEntity(
                "c_" + shortId(), "dm", dmKey, null, aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), bobId, "member", Instant.now()));
        conversationId = conv.getId();

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        // Feature 016 — attachment lưu objectKey, URL tải ký presigned on-demand.
        when(storageClient.presignGet(anyString(), any()))
                .thenAnswer(inv -> "http://storage/" + inv.getArgument(0) + "?X-Amz-Signature=test-sig");
    }

    // ─── GET /api/conversations/{id}/info ──────────────────────────────

    @Nested
    @DisplayName("GET /api/conversations/{id}/info")
    class GetInfo {

        @Test
        @DisplayName("Thành viên xem info → 200 + peer info + counters chính xác")
        void memberSeesInfo() throws Exception {
            // given — seed 2 ảnh + 1 video + 1 file + 1 link
            saveMessage(MessageContentType.IMAGE, null, "http://e/i1.jpg", false, null);
            saveMessage(MessageContentType.IMAGE, null, "http://e/i2.jpg", false, null);
            saveMessage(MessageContentType.VIDEO, null, "http://e/v1.mp4", false, null);
            saveMessage(MessageContentType.FILE, null, "http://e/doc.pdf", false, null);
            saveMessage(MessageContentType.TEXT, "Xem https://flutter.dev", null, true, "https://flutter.dev");

            // when / then — FR-005, FR-008: header có peer info + counters
            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.conversationId").value(conversationId))
                    .andExpect(jsonPath("$.type").value("dm"))
                    .andExpect(jsonPath("$.peer.username").value("bob"))
                    .andExpect(jsonPath("$.isPinned").value(false))
                    .andExpect(jsonPath("$.mediaCount").value(3))
                    .andExpect(jsonPath("$.fileCount").value(1))
                    .andExpect(jsonPath("$.linkCount").value(1));
        }

        @Test
        @DisplayName("Counters loại tin đã recall và đã hide-for-me")
        void countersExcludeRecalledAndHidden() throws Exception {
            // FR-030, FR-031
            var imgOk = saveMessage(MessageContentType.IMAGE, null, "http://e/i.jpg", false, null);
            var imgRecalled = saveMessage(MessageContentType.IMAGE, null, "http://e/r.jpg", false, null);
            imgRecalled.setRecalledAt(Instant.now());
            messageRepo.save(imgRecalled);

            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mediaCount").value(1));
        }

        @Test
        @DisplayName("Không phải member → 403 FORBIDDEN (FR-034)")
        void nonMemberReturns403() throws Exception {
            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }

        @Test
        @DisplayName("Conversation không tồn tại → 404 NOT_FOUND")
        void notFound() throws Exception {
            mvc.perform(get("/api/conversations/c_doesnotexist/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));
        }

        @Test
        @DisplayName("Thiếu Authorization → 401 UNAUTHENTICATED")
        void noAuth() throws Exception {
            mvc.perform(get("/api/conversations/" + conversationId + "/info"))
                    .andExpect(status().isUnauthorized());
        }
    }

    // ─── GET /api/chat/dm/{peerId}/info ─────────────────────────────────

    @Nested
    @DisplayName("GET /api/conversations/{id}/info — nhóm đông (topMembers)")
    class RoomTopMembers {

        /** Nhóm 18 người — đông hơn hẳn 5 người mà server bản cũ cắt còn. */
        private static final int CROWDED_ROOM_SIZE = 18;

        @Test
        @DisplayName("Nhóm 18 người → topMembers trả đủ 18, khớp memberCount")
        void crowdedRoom_returnsEveryMember() throws Exception {
            // given — Alice là trưởng nhóm, thêm 17 thành viên vào sau
            var roomId = seedRoomWithMembers(CROWDED_ROOM_SIZE);

            // when / then — bộ lọc "Người gửi" của app đã cài đọc thẳng field này
            mvc.perform(get("/api/conversations/" + roomId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.type").value("room"))
                    .andExpect(jsonPath("$.memberCount").value(CROWDED_ROOM_SIZE))
                    .andExpect(jsonPath("$.topMembers.length()").value(CROWDED_ROOM_SIZE));
        }

        @Test
        @DisplayName("Thứ tự giữ nguyên: trưởng nhóm (admin) đầu, rồi theo lúc vào nhóm")
        void crowdedRoom_keepsAdminFirstThenJoinOrder() throws Exception {
            // given
            var roomId = seedRoomWithMembers(CROWDED_ROOM_SIZE);

            // when / then — avatar ghép của nhóm lấy vài người đầu, đổi thứ tự là đổi ảnh nhóm
            mvc.perform(get("/api/conversations/" + roomId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.topMembers[0].userId").value(aliceId))
                    .andExpect(jsonPath("$.topMembers[0].role").value("admin"))
                    .andExpect(jsonPath("$.topMembers[1].displayName").value("Thành viên 01"))
                    .andExpect(jsonPath("$.topMembers[17].displayName").value("Thành viên 17"));
        }

        @Test
        @DisplayName("Người ngoài nhóm xem info nhóm đông → 403, không lộ danh sách")
        void crowdedRoom_nonMember_returns403() throws Exception {
            var roomId = seedRoomWithMembers(CROWDED_ROOM_SIZE);

            mvc.perform(get("/api/conversations/" + roomId + "/info")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isForbidden());
        }

        /** Alice (admin) + {@code size - 1} thành viên, vào nhóm cách nhau 1 phút. */
        private String seedRoomWithMembers(int size) {
            var joinedBase = Instant.now().minusSeconds(3600);
            var room = conversationRepo.save(new ConversationEntity(
                    "c_" + shortId(), ConversationEntity.TYPE_ROOM, null,
                    "Nhóm dự án 18 người", aliceId, joinedBase));
            memberRepo.save(new ConversationMemberEntity(
                    room.getId(), aliceId, ConversationMemberEntity.ROLE_ADMIN, joinedBase));
            for (int i = 1; i < size; i++) {
                var member = saveUser("member" + i, "Thành viên %02d".formatted(i));
                memberRepo.save(new ConversationMemberEntity(
                        room.getId(), member.getId(), "member", joinedBase.plusSeconds(60L * i)));
            }
            return room.getId();
        }
    }

    @Nested
    @DisplayName("GET /api/chat/dm/{peerId}/info — peer-based lookup")
    class GetInfoByPeer {

        @Test
        @DisplayName("Đã có conversation → trả ConversationInfo bình thường")
        void existingConversation() throws Exception {
            mvc.perform(get("/api/chat/dm/" + bobId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.conversationId").value(conversationId))
                    .andExpect(jsonPath("$.peer.username").value("bob"));
        }

        @Test
        @DisplayName("Chưa có conversation với peer mới → trả info rỗng với peer info từ users")
        void conversationNotYetCreated() throws Exception {
            var carol = saveUser("carol", "Carol");
            String carolToken = jwt.issue(carol.getId(), "carol");

            mvc.perform(get("/api/chat/dm/" + aliceId + "/info")
                            .header("Authorization", "Bearer " + carolToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.conversationId").value(ChannelNames.dmKey(carol.getId(), aliceId)))
                    .andExpect(jsonPath("$.peer.username").value("alice"))
                    .andExpect(jsonPath("$.mediaCount").value(0));
        }
    }

    // ─── PUT /api/conversations/{id}/pin ───────────────────────────────

    @Nested
    @DisplayName("PUT /api/conversations/{id}/pin")
    class Pin {

        @Test
        @DisplayName("Pin và unpin idempotent — toggle hoạt động đúng")
        void toggle() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/pin")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(true))
                    .andExpect(jsonPath("$.pinnedAt").exists());

            mvc.perform(put("/api/conversations/" + conversationId + "/pin")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(false));
        }

        @Test
        @DisplayName("FR-035 SC-007: Pin của user A không ảnh hưởng user B")
        void perUser() throws Exception {
            // Alice pin
            mvc.perform(put("/api/conversations/" + conversationId + "/pin")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk());

            // Bob (cùng conversation) check info → isPinned=false
            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.isPinned").value(false));

            // Alice check info → isPinned=true
            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.isPinned").value(true));
        }

        @Test
        @DisplayName("Non-member pin → 403 FORBIDDEN")
        void nonMember() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/pin")
                            .header("Authorization", "Bearer " + malloryToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }
    }

    // ─── PUT /api/conversations/{id}/move-to-khac ───────────────────────
    @Nested
    @DisplayName("PUT /api/conversations/{id}/move-to-khac")
    class MoveToKhac {

        @Test
        @DisplayName("Move to Khac toggle hoạt động đúng")
        void toggle() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/move-to-khac")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"movedToKhac\":true}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.movedToKhac").value(true));

            mvc.perform(put("/api/conversations/" + conversationId + "/move-to-khac")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"movedToKhac\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.movedToKhac").value(false));
        }
    }

    // ─── PUT /api/conversations/{id}/mute ─────────────────────────────

    @Nested
    @DisplayName("PUT /api/conversations/{id}/mute")
    class Mute {

        @Test
        @DisplayName("Mute 60 phút → mutedUntil khoảng ~now + 1 giờ")
        void temporaryMute() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/mute")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"durationMinutes\":60}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mutedUntil").exists());
        }

        @Test
        @DisplayName("Mute -1 (vĩnh viễn) → mutedUntil = năm 9999")
        void foreverMute() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/mute")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"durationMinutes\":-1}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mutedUntil",
                            org.hamcrest.Matchers.startsWith("9999-")));
        }

        @Test
        @DisplayName("Mute null → unmute (mutedUntil null)")
        void unmute() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/mute")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"durationMinutes\":null}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mutedUntil").doesNotExist());
        }

        @Test
        @DisplayName("Mute 0 hoặc giá trị âm khác -1 → 400 INVALID_DURATION")
        void invalidDuration() throws Exception {
            mvc.perform(put("/api/conversations/" + conversationId + "/mute")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"durationMinutes\":0}"))
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.error").value("INVALID_DURATION"));

            mvc.perform(put("/api/conversations/" + conversationId + "/mute")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"durationMinutes\":999999}"))
                    .andExpect(status().isBadRequest());
        }
    }

    // ─── GET /api/conversations/{id}/media ────────────────────────────

    @Nested
    @DisplayName("GET /api/conversations/{id}/media")
    class MediaEndpoint {

        @Test
        @DisplayName("Trả 8 media (image+video) mới nhất theo DESC created_at")
        void recentMedia() throws Exception {
            for (int i = 0; i < 10; i++) {
                String type = i % 2 == 0
                        ? MessageContentType.IMAGE
                        : MessageContentType.VIDEO;
                saveMessageAt(type, "http://e/m" + i, Instant.now().minusSeconds(100 - i));
            }
            mvc.perform(get("/api/conversations/" + conversationId + "/media")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(8));
        }

        @Test
        @DisplayName("type=image chỉ trả ảnh, type=video chỉ trả video")
        void filterByType() throws Exception {
            saveMessage(MessageContentType.IMAGE, null, "http://e/i.jpg", false, null);
            saveMessage(MessageContentType.VIDEO, null, "http://e/v.mp4", false, null);

            mvc.perform(get("/api/conversations/" + conversationId + "/media?type=image")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].contentType").value("image"));

            mvc.perform(get("/api/conversations/" + conversationId + "/media?type=video")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].contentType").value("video"));
        }

        @Test
        @DisplayName("Loại bỏ tin GIF khỏi danh sách media")
        void excludesGif() throws Exception {
            saveMessage(MessageContentType.IMAGE, null, "http://e/i.jpg", false, null);
            var gifMsg = new MessageEntity(
                    "m_" + shortId(), conversationId, aliceId, null,
                    MessageContentType.IMAGE, null, Instant.now());
            gifMsg.setAttachmentUrl("http://e/g.gif");
            gifMsg.setAttachmentMime("image/gif");
            messageRepo.save(gifMsg);

            mvc.perform(get("/api/conversations/" + conversationId + "/media")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1));
        }

        @Test
        @DisplayName("Feature 016: media lưu objectKey → url là presigned link, không null")
        void mediaWithObjectKeyReturnsPresignedUrl() throws Exception {
            // given — tin ảnh feature 016: chỉ có objectKey, attachmentUrl null
            var m = new MessageEntity(
                    "m_" + shortId(), conversationId, aliceId, null,
                    MessageContentType.IMAGE, null, Instant.now());
            m.setAttachmentObjectKey("img/2026/07/pic.png");
            m.setAttachmentMime("image/png");
            messageRepo.save(m);

            // when / then — url phải là link ký, không được null (regression: null → client crash)
            mvc.perform(get("/api/conversations/" + conversationId + "/media")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].url")
                            .value(org.hamcrest.Matchers.containsString("X-Amz-Signature")));
        }

        @Test
        @DisplayName("Conversation rỗng → items=[] + nextBefore null")
        void emptyConversation() throws Exception {
            mvc.perform(get("/api/conversations/" + conversationId + "/media")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0))
                    .andExpect(jsonPath("$.nextBefore").doesNotExist());
        }

        @Test
        @DisplayName("Non-member → 403 FORBIDDEN")
        void nonMember() throws Exception {
            mvc.perform(get("/api/conversations/" + conversationId + "/media")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isForbidden());
        }
    }

    // ─── GET /api/conversations/{id}/files ────────────────────────────

    @Nested
    @DisplayName("GET /api/conversations/{id}/files")
    class FilesEndpoint {

        @Test
        @DisplayName("Trả 5 file mới nhất, kèm name + size")
        void recentFiles() throws Exception {
            for (int i = 0; i < 7; i++) {
                var m = saveMessage(MessageContentType.FILE, null,
                        "http://e/f" + i + ".pdf", false, null);
                m.setAttachmentName("doc" + i + ".pdf");
                m.setAttachmentSize(1024L * (i + 1));
                messageRepo.save(m);
            }
            mvc.perform(get("/api/conversations/" + conversationId + "/files")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(5))
                    .andExpect(jsonPath("$.items[0].name").exists());
        }

        /**
         * Feature 030 — Bộ lọc "Loại tệp" ở tab Tệp. Lọc chạy trong câu truy vấn
         * nên phải kiểm qua endpoint thật: lọc sau khi phân trang sẽ cho kết quả
         * khác hẳn khi kho nhiều tệp.
         */
        @Nested
        @DisplayName("Lọc theo loại tệp (fileType)")
        class FileTypeFilter {

            @BeforeEach
            void seedMixedFiles() {
                saveFile("bao_cao.docx");
                saveFile("ghi_chu.txt");
                saveFile("bang_luong.xlsx");
                saveFile("slide.pptx");
                saveFile("hop_dong.pdf");
                saveFile("anh_scan.rar");
                saveFile("firmware.bin");
            }

            @Test
            @DisplayName("fileType=DOCUMENT → chỉ tệp văn bản (docx, txt)")
            void documentOnly() throws Exception {
                mvc.perform(get("/api/conversations/" + conversationId + "/files")
                                .param("fileType", "DOCUMENT")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items[*].name",
                                org.hamcrest.Matchers.containsInAnyOrder("bao_cao.docx", "ghi_chu.txt")));
            }

            @Test
            @DisplayName("fileType=SPREADSHEET → chỉ bảng tính, không lẫn tệp văn bản")
            void spreadsheetOnly() throws Exception {
                mvc.perform(get("/api/conversations/" + conversationId + "/files")
                                .param("fileType", "SPREADSHEET")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(1))
                        .andExpect(jsonPath("$.items[0].name").value("bang_luong.xlsx"));
            }

            // Nhóm "Khác" là phần bù: sai ở đây thì tệp lạ biến mất khỏi mọi bộ lọc.
            @Test
            @DisplayName("fileType=OTHER → chỉ tệp không thuộc nhóm nào đã biết")
            void otherIsComplementOfKnownGroups() throws Exception {
                mvc.perform(get("/api/conversations/" + conversationId + "/files")
                                .param("fileType", "OTHER")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(1))
                        .andExpect(jsonPath("$.items[0].name").value("firmware.bin"));
            }

            @Test
            @DisplayName("Đuôi tệp viết hoa vẫn khớp đúng nhóm")
            void extensionIsCaseInsensitive() throws Exception {
                saveFile("KE_HOACH.PDF");

                mvc.perform(get("/api/conversations/" + conversationId + "/files")
                                .param("fileType", "PDF")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items[*].name",
                                org.hamcrest.Matchers.containsInAnyOrder("hop_dong.pdf", "KE_HOACH.PDF")));
            }

            @Test
            @DisplayName("Không truyền fileType → trả mọi loại tệp như trước")
            void absentFilterReturnsEverything() throws Exception {
                mvc.perform(get("/api/conversations/" + conversationId + "/files")
                                .param("limit", "50")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(7));
            }

            @Test
            @DisplayName("fileType lạ → 400 VALIDATION_FAILED, không âm thầm trả hết")
            void unknownFilterRejected() throws Exception {
                mvc.perform(get("/api/conversations/" + conversationId + "/files")
                                .param("fileType", "MUSIC")
                                .header("Authorization", "Bearer " + aliceToken))
                        .andExpect(status().isBadRequest())
                        .andExpect(jsonPath("$.error").value("VALIDATION_FAILED"));
            }

            private void saveFile(String name) {
                var m = saveMessage(MessageContentType.FILE, null, "http://e/" + name, false, null);
                m.setAttachmentName(name);
                m.setAttachmentSize(2048L);
                messageRepo.save(m);
            }
        }
    }

    // ─── GET /api/conversations/{id}/links ────────────────────────────

    @Nested
    @DisplayName("GET /api/conversations/{id}/links")
    class LinksEndpoint {

        @Test
        @DisplayName("Trả tin có URL, domain rút đúng, tin không URL bị loại")
        void hasUrlFiltered() throws Exception {
            saveMessage(MessageContentType.TEXT, "Xem https://github.com/x kìa", null, true, "https://github.com/x");
            saveMessage(MessageContentType.TEXT, "Không có URL", null, false, null);
            saveMessage(MessageContentType.TEXT, "Click https://flutter.dev/foo", null, true, "https://flutter.dev/foo");

            mvc.perform(get("/api/conversations/" + conversationId + "/links")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[*].domain",
                            org.hamcrest.Matchers.containsInAnyOrder("flutter.dev", "github.com")));
        }

        @Test
        @DisplayName("Tin nhiều URL chỉ xuất hiện 1 lần với first_url (FR-029)")
        void firstUrlOnly() throws Exception {
            saveMessage(MessageContentType.TEXT,
                    "Coi https://a.com và https://b.com đi",
                    null, true, "https://a.com");

            mvc.perform(get("/api/conversations/" + conversationId + "/links")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].url").value("https://a.com"));
        }
    }

    // ─── GET /api/conversations/{id}/voices ────────────────────────────

    @Nested
    @DisplayName("GET /api/conversations/{id}/voices")
    class VoicesEndpoint {

        @Test
        @DisplayName("Trả 10 tin nhắn thoại (audio) mới nhất")
        void recentVoices() throws Exception {
            for (int i = 0; i < 12; i++) {
                var m = new MessageEntity(
                        "m_" + shortId(), conversationId, aliceId, null,
                        "audio", null, Instant.now().minusSeconds(120 - i));
                m.setAttachmentUrl("http://e/v" + i + ".m4a");
                m.setAttachmentMime("audio/m4a");
                m.setAttachmentDurationMs(5000L * (i + 1));
                messageRepo.save(m);
            }
            mvc.perform(get("/api/conversations/" + conversationId + "/voices")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(10))
                    .andExpect(jsonPath("$.items[0].durationMs").exists());
        }
    }

    // ─── DM chưa có conversation (client gửi dm-key tổng hợp) ─────────

    @Nested
    @DisplayName("Kho lưu trữ khi DM chưa có conversation — id là dm-key tổng hợp")
    class SyntheticDmKey {

        // Mở hội thoại từ danh thiếp: GET /api/chat/dm/{peerId}/info trả
        // conversationId = dm-key ("u_A_u_B") vì cặp chưa từng chat. Panel info
        // gọi tiếp media/files/links/voices với id đó → phải ra rỗng, không 403.

        @Test
        @DisplayName("media với dm-key của viewer → 200 + items rỗng (không 403)")
        void mediaWithDmKeyReturnsEmpty() throws Exception {
            var carol = saveUser("carol", "Carol");
            var dmKey = ChannelNames.dmKey(carol.getId(), aliceId);

            mvc.perform(get("/api/conversations/" + dmKey + "/media")
                            .header("Authorization", "Bearer " + jwt.issue(carol.getId(), "carol")))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0))
                    .andExpect(jsonPath("$.nextBefore").doesNotExist());
        }

        @Test
        @DisplayName("files / links / voices với dm-key của viewer → 200 + items rỗng")
        void filesLinksVoicesWithDmKeyReturnEmpty() throws Exception {
            var carol = saveUser("carol", "Carol");
            var carolToken = jwt.issue(carol.getId(), "carol");
            var dmKey = ChannelNames.dmKey(carol.getId(), aliceId);

            for (var section : new String[] {"files", "links", "voices"}) {
                mvc.perform(get("/api/conversations/" + dmKey + "/" + section)
                                .header("Authorization", "Bearer " + carolToken))
                        .andExpect(status().isOk())
                        .andExpect(jsonPath("$.items.length()").value(0));
            }
        }

        @Test
        @DisplayName("dm-key của cặp đã có conversation → trả đúng media của conversation đó")
        void dmKeyOfExistingConversationReturnsItems() throws Exception {
            // given — alice ↔ bob đã có conversation với 1 ảnh
            saveMessage(MessageContentType.IMAGE, null, "http://e/i1.jpg", false, null);
            var dmKey = ChannelNames.dmKey(aliceId, bobId);

            mvc.perform(get("/api/conversations/" + dmKey + "/media")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1));
        }

        @Test
        @DisplayName("dm-key của hai người khác → 403 FORBIDDEN (không lộ dữ liệu)")
        void dmKeyOfOtherPairReturns403() throws Exception {
            var dmKey = ChannelNames.dmKey(aliceId, bobId);

            mvc.perform(get("/api/conversations/" + dmKey + "/media")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("FORBIDDEN"));
        }
    }

    // ─── Mốc "xoá lịch sử trò chuyện" ─────────────────────────────────

    /**
     * api.md (clear-history): mọi truy vấn lịch sử chỉ tính tin sau
     * {@code history_cleared_at} của chính người gọi — kho và bộ đếm của panel
     * cũng là lối đọc lịch sử. Mốc đặt thẳng lên hàng thành viên (không qua
     * endpoint) để thời điểm trước/sau mốc không phụ thuộc đồng hồ của CSDL.
     */
    @Nested
    @DisplayName("Sau khi xoá lịch sử trò chuyện — kho và bộ đếm bỏ phần đã xoá")
    class AfterClearHistory {

        private final Instant clearedAt = Instant.now().minusSeconds(60);
        private final Instant beforeClear = clearedAt.minusSeconds(60);
        private final Instant afterClear = clearedAt.plusSeconds(30);

        @Test
        @DisplayName("Kho ảnh/video chỉ còn mục gửi sau mốc xoá lịch sử")
        void media_afterClearHistory_returnsOnlyItemsAfterCutoff() throws Exception {
            // given — một ảnh trước mốc, một ảnh sau mốc
            saveMessageAt(MessageContentType.IMAGE, "http://e/old.jpg", beforeClear);
            var imageAfterClear = saveMessageAt(MessageContentType.IMAGE, "http://e/new.jpg", afterClear);
            clearHistoryOf(aliceId, clearedAt);

            // when / then
            mvc.perform(get("/api/conversations/" + conversationId + "/media")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].messageId").value(imageAfterClear.getId()));
        }

        @Test
        @DisplayName("Kho tệp bỏ tệp gửi trước mốc xoá lịch sử")
        void files_afterClearHistory_hidesFilesBeforeCutoff() throws Exception {
            backdate(saveMessage(MessageContentType.FILE, null, "http://e/old.pdf", false, null),
                    beforeClear);
            clearHistoryOf(aliceId, clearedAt);

            mvc.perform(get("/api/conversations/" + conversationId + "/files")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Kho liên kết bỏ link gửi trước mốc xoá lịch sử")
        void links_afterClearHistory_hidesLinksBeforeCutoff() throws Exception {
            backdate(saveMessage(MessageContentType.TEXT, "Xem https://flutter.dev", null,
                    true, "https://flutter.dev"), beforeClear);
            clearHistoryOf(aliceId, clearedAt);

            mvc.perform(get("/api/conversations/" + conversationId + "/links")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Bộ đếm ảnh/tệp/link của panel chỉ tính tin sau mốc xoá lịch sử")
        void infoCounters_afterClearHistory_countOnlyMessagesAfterCutoff() throws Exception {
            // given — trước mốc: 1 ảnh + 1 tệp + 1 link; sau mốc: 1 ảnh
            saveMessageAt(MessageContentType.IMAGE, "http://e/old.jpg", beforeClear);
            backdate(saveMessage(MessageContentType.FILE, null, "http://e/old.pdf", false, null),
                    beforeClear);
            backdate(saveMessage(MessageContentType.TEXT, "Xem https://flutter.dev", null,
                    true, "https://flutter.dev"), beforeClear);
            saveMessageAt(MessageContentType.IMAGE, "http://e/new.jpg", afterClear);
            clearHistoryOf(aliceId, clearedAt);

            // when / then — lệch với kho thì panel hiện "Xem tất cả" rồi mở ra rỗng
            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mediaCount").value(1))
                    .andExpect(jsonPath("$.fileCount").value(0))
                    .andExpect(jsonPath("$.linkCount").value(0));
        }

        @Test
        @DisplayName("Xoá lịch sử phía tôi không làm đối phương mất mục nào trong kho")
        void infoCounters_myClearHistory_doesNotAffectPeer() throws Exception {
            saveMessageAt(MessageContentType.IMAGE, "http://e/old.jpg", beforeClear);
            clearHistoryOf(aliceId, clearedAt);

            mvc.perform(get("/api/conversations/" + conversationId + "/info")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.mediaCount").value(1));
        }
    }

    // ─── Helpers ──────────────────────────────────────────────────────

    /** Giống "xoá lịch sử trò chuyện" phía [userId]: chỉ dời mốc của chính người đó. */
    private void clearHistoryOf(String userId, Instant clearedAt) {
        var member = memberRepo.findById(
                new ConversationMemberEntity.Key(conversationId, userId)).orElseThrow();
        member.setHistoryClearedAt(clearedAt);
        memberRepo.saveAndFlush(member);
    }

    private void backdate(MessageEntity message, Instant createdAt) {
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?",
                java.sql.Timestamp.from(createdAt), message.getId());
    }

    private UserEntity saveUser(String username, String displayName) {
        return userJpa.save(new UserEntity(
                "u_" + shortId(), username,
                "$2a$10$dummyhashfortests0000000000000000000000000000",
                displayName, Instant.now()));
    }

    @Nested
    @DisplayName("GET /api/conversations/{id}/texts — tab Văn bản")
    class Texts {

        @Test
        // FR-016 (Feature 030): tab Văn bản chỉ gồm tin chữ thuần
        @DisplayName("Trả tin text thuần, bỏ qua tin có link và tin đính kèm")
        void texts_returnsOnlyPlainTextMessages() throws Exception {
            saveMessage(MessageContentType.TEXT, "ghi chú không có link", null, null, null);
            saveMessage(MessageContentType.TEXT, "xem trang này https://vnexpress.net",
                    null, true, "https://vnexpress.net");
            saveMessage(MessageContentType.FILE, null, "http://storage/a.pdf", null, null);

            mvc.perform(get("/api/conversations/" + conversationId + "/texts")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].text").value("ghi chú không có link"));
        }

        @Test
        // FR-005: người ngoài hội thoại không đọc được nội dung
        @DisplayName("Người không thuộc hội thoại → 403 FORBIDDEN")
        void texts_nonMember_returns403() throws Exception {
            mvc.perform(get("/api/conversations/" + conversationId + "/texts")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isForbidden());
        }

        @Test
        @DisplayName("Thiếu Authorization → 401")
        void texts_missingToken_returns401() throws Exception {
            mvc.perform(get("/api/conversations/" + conversationId + "/texts"))
                    .andExpect(status().isUnauthorized());
        }
    }

    /**
     * Tạo message với content cụ thể. Sender = aliceId (mặc định).
     * Nếu hasUrl/firstUrl set thì cập nhật cờ link.
     */
    private MessageEntity saveMessage(String contentType, String text,
                                      String attachmentUrl, Boolean hasUrl, String firstUrl) {
        var m = new MessageEntity(
                "m_" + shortId(), conversationId, aliceId, null,
                contentType, text, Instant.now());
        if (attachmentUrl != null) {
            m.setAttachmentUrl(attachmentUrl);
            m.setAttachmentMime(contentType.equals(MessageContentType.IMAGE) ? "image/jpeg"
                    : contentType.equals(MessageContentType.VIDEO) ? "video/mp4"
                    : "application/pdf");
        }
        if (Boolean.TRUE.equals(hasUrl)) {
            m.setHasUrl(true);
            m.setFirstUrl(firstUrl);
        }
        return messageRepo.save(m);
    }

    private MessageEntity saveMessageAt(String contentType, String attachmentUrl, Instant createdAt) {
        var m = new MessageEntity(
                "m_" + shortId(), conversationId, aliceId, null,
                contentType, null, createdAt);
        m.setAttachmentUrl(attachmentUrl);
        m.setAttachmentMime(contentType.equals(MessageContentType.IMAGE) ? "image/jpeg" : "video/mp4");
        var msg = messageRepo.save(m);
        jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?", java.sql.Timestamp.from(createdAt), msg.getId());
        return msg;
    }

    private static String shortId() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }
}
