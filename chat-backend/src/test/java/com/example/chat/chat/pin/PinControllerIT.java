package com.example.chat.chat.pin;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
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

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class PinControllerIT {

    @Autowired private MockMvc mvc;
    @Autowired private ObjectMapper json;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessagePinRepository pinRepo;
    @Autowired private MessagePinEventRepository pinEventRepo;
    @Autowired private AppJwtService jwt;
    @Autowired private com.example.chat.common.ratelimit.RateLimitInterceptor rateLimitInterceptor;
    @Autowired private com.example.chat.common.ratelimit.RateLimiterRegistry rateLimiterRegistry;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private String malloryId;
    private String aliceToken;
    private String bobToken;
    private String malloryToken;
    private String messageId;
    private String dmChannel;

    @BeforeEach
    void setUp() {
        pinEventRepo.deleteAll();
        pinRepo.deleteAll();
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

        var dmKey = ChannelNames.dmKey(aliceId, bobId);
        var conv = conversationRepo.save(new ConversationEntity(
                "c_" + shortId(), "dm", dmKey, null, aliceId, Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), aliceId, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), bobId, "member", Instant.now()));
        var msg = messageRepo.save(new MessageEntity(
                "m_" + shortId(), conv.getId(), aliceId, null, "text", "hello bob", Instant.now()));
        messageId = msg.getId();
        dmChannel = ChannelNames.dm(aliceId, bobId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Nested
    @DisplayName("PUT /api/chat/messages/{id}/pin — Set pin")
    class SetPin {

        @Test
        @DisplayName("Member ghim tin lần đầu → 200 + persist + publish event pin=true")
        void pin_firstTime_persistsAndPublishes() throws Exception {
            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.messageId").value(messageId))
                    .andExpect(jsonPath("$.pinned").value(true))
                    .andExpect(jsonPath("$.pinnedBy").value(aliceId))
                    .andExpect(jsonPath("$.pinnedAt").isNumber());

            assertThat(pinRepo.findById(messageId)).isPresent();

            ArgumentCaptor<Object> payload = ArgumentCaptor.forClass(Object.class);
            // RT-01: pin event qua outbox → publish bất đồng bộ, chờ bằng timeout.
            verify(centrifugoClient, timeout(2000)).publish(eq(dmChannel), payload.capture());
            var node = json.valueToTree(payload.getValue());
            assertThat(node.get("type").asText()).isEqualTo("pin");
            assertThat(node.get("pinned").asBoolean()).isTrue();
            assertThat(node.get("messageId").asText()).isEqualTo(messageId);
            assertThat(node.get("pinnedBy").asText()).isEqualTo(aliceId);
            assertThat(node.get("action").asText()).isEqualTo("pin");
            assertThat(node.get("actorId").asText()).isEqualTo(aliceId);
            assertThat(node.get("eventId").asText()).startsWith("pe_");
            assertThat(node.get("messagePreview").asText()).isEqualTo("hello bob");
        }

        @Test
        @DisplayName("Pin lần đầu cũng log 1 row vào message_pin_events với action=pin")
        void pin_firstTime_logsEvent() throws Exception {
            pin(aliceToken);
            assertThat(pinEventRepo.count()).isEqualTo(1);
            var event = pinEventRepo.findAll().get(0);
            assertThat(event.getAction()).isEqualTo("pin");
            assertThat(event.getActorId()).isEqualTo(aliceId);
            assertThat(event.getMessagePreview()).isEqualTo("hello bob");
        }

        @Test
        @DisplayName("Pin idempotent: gọi 2 lần → 1 event log (không nhân đôi)")
        void pin_idempotent_doesNotDoubleLog() throws Exception {
            pin(aliceToken);
            pin(aliceToken);
            assertThat(pinEventRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Pin rồi unpin → log thành 2 events liên tiếp (pin → unpin)")
        void pinThenUnpin_logsTwoEvents() throws Exception {
            pin(aliceToken);

            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":false}"))
                    .andExpect(status().isOk());

            assertThat(pinEventRepo.count()).isEqualTo(2);
            var events = pinEventRepo.findAll();
            events.sort(java.util.Comparator.comparing(MessagePinEventEntity::getCreatedAt));
            assertThat(events.get(0).getAction()).isEqualTo("pin");
            assertThat(events.get(0).getActorId()).isEqualTo(aliceId);
            assertThat(events.get(1).getAction()).isEqualTo("unpin");
            assertThat(events.get(1).getActorId()).isEqualTo(bobId);
        }

        @Test
        @DisplayName("Ghim 2 lần liên tiếp → idempotent: chỉ persist + publish 1 lần, lần 2 trả pinnedBy gốc")
        void pin_idempotent() throws Exception {
            pin(aliceToken);
            pin(aliceToken);

            assertThat(pinRepo.count()).isEqualTo(1);
            verify(centrifugoClient, timeout(2000).times(1)).publish(eq(dmChannel), any());
        }

        @Test
        @DisplayName("Bob bỏ ghim tin do Alice ghim → state = unpinned, publish event pin=false")
        void unpin_byOtherMember_works() throws Exception {
            pin(aliceToken);

            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(false))
                    .andExpect(jsonPath("$.pinnedBy").value(org.hamcrest.Matchers.nullValue()))
                    .andExpect(jsonPath("$.pinnedAt").value(org.hamcrest.Matchers.nullValue()));

            assertThat(pinRepo.count()).isZero();
            // 1 publish khi pin + 1 publish khi unpin
            verify(centrifugoClient, timeout(2000).times(2)).publish(eq(dmChannel), any());
        }

        @Test
        @DisplayName("Bỏ ghim tin chưa được ghim → no-op (không publish, trả pinned=false)")
        void unpin_whenNotPinned_isNoop() throws Exception {
            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(false));

            verify(centrifugoClient, never()).publish(any(), any());
        }
    }

    @Nested
    @DisplayName("Auth & quyền")
    class AuthAndPermissions {

        @Test
        @DisplayName("Thiếu Authorization header → 401")
        void missingToken_returns401() throws Exception {
            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isUnauthorized());
        }

        @Test
        @DisplayName("Non-member ghim tin của conversation khác → 404 NOT_FOUND")
        void nonMember_returns404() throws Exception {
            mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                            .header("Authorization", "Bearer " + malloryToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isNotFound())
                    .andExpect(jsonPath("$.error").value("NOT_FOUND"));

            assertThat(pinRepo.count()).isZero();
        }

        @Test
        @DisplayName("messageId không tồn tại → 404 NOT_FOUND")
        void unknownMessage_returns404() throws Exception {
            mvc.perform(put("/api/chat/messages/m_doesnotexist/pin")
                            .header("Authorization", "Bearer " + aliceToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isNotFound());
        }
    }

    @Nested
    @DisplayName("GET /api/chat/dm/{peerId}/pins — List pins")
    class ListPins {

        @Test
        @DisplayName("DM có 2 tin ghim → trả về sort theo pinnedAt giảm dần, kèm full message data")
        void list_sortByPinnedAtDesc() throws Exception {
            // ghim msg đầu (do Alice tạo trong setup)
            pin(aliceToken);

            // tạo và ghim msg thứ hai
            var conv = conversationRepo.findByDmKey(ChannelNames.dmKey(aliceId, bobId)).orElseThrow();
            var second = messageRepo.save(new MessageEntity(
                    "m_" + shortId(), conv.getId(), bobId, null, "text", "second", Instant.now().plusMillis(100)));
            Thread.sleep(20);
            mvc.perform(put("/api/chat/messages/" + second.getId() + "/pin")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk());

            mvc.perform(get("/api/chat/dm/" + bobId + "/pins")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    // tin ghim sau cùng phải xuất hiện đầu danh sách
                    .andExpect(jsonPath("$.items[0].pinnedBy").value(bobId))
                    .andExpect(jsonPath("$.items[0].message.text").value("second"))
                    .andExpect(jsonPath("$.items[1].pinnedBy").value(aliceId))
                    .andExpect(jsonPath("$.items[1].message.text").value("hello bob"));
        }

        @Test
        @DisplayName("DM chưa có hội thoại nào → trả items rỗng (không 404)")
        void list_noConversation_returnsEmpty() throws Exception {
            // Mallory và Bob chưa từng chat
            mvc.perform(get("/api/chat/dm/" + bobId + "/pins")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(0));
        }

        @Test
        @DisplayName("Thiếu token → 401")
        void missingToken_returns401() throws Exception {
            mvc.perform(get("/api/chat/dm/" + bobId + "/pins"))
                    .andExpect(status().isUnauthorized());
        }
    }

    @Nested
    @DisplayName("Ghim tin nhắn trong nhóm (Feature 025)")
    class RoomPins {

        private String roomId;
        private String roomMessageId;
        private String roomChannel;

        @BeforeEach
        void setUpRoom() {
            // Nhóm gồm Alice + Bob; Mallory cố tình đứng ngoài để kiểm quyền.
            roomId = "c_" + shortId();
            conversationRepo.save(new ConversationEntity(
                    roomId, ConversationEntity.TYPE_ROOM, null, "Nhóm dự án", aliceId, Instant.now()));
            memberRepo.save(new ConversationMemberEntity(roomId, aliceId, "admin", Instant.now()));
            memberRepo.save(new ConversationMemberEntity(roomId, bobId, "member", Instant.now()));

            roomMessageId = saveRoomMessage(aliceId, "địa điểm họp: tầng 3").getId();
            roomChannel = ChannelNames.room(roomId);
        }

        @Test
        @DisplayName("Thành viên ghim tin trong nhóm → 200 + persist (trước đây bị chặn 400 UNSUPPORTED)")
        void pinMessage_inRoomAsMember_returns200() throws Exception {
            // FR-001: mở ghim cho hội thoại kiểu nhóm
            pinRoomMessage(aliceToken, roomMessageId);

            assertThat(pinRepo.findById(roomMessageId)).isPresent();
            assertThat(pinRepo.findById(roomMessageId).orElseThrow().getPinnedBy()).isEqualTo(aliceId);
        }

        @Test
        @DisplayName("Thành viên thường bỏ ghim tin do chủ nhóm ghim → 200 (ghim là tài sản chung)")
        void unpinMessage_byDifferentMember_returns200() throws Exception {
            // FR-002, FR-003: mọi thành viên đều bỏ ghim được, không phân biệt vai trò
            pinRoomMessage(aliceToken, roomMessageId);

            mvc.perform(put("/api/chat/messages/" + roomMessageId + "/pin")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":false}"))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.pinned").value(false));

            assertThat(pinRepo.findById(roomMessageId)).isEmpty();
        }

        @Test
        @DisplayName("Người ngoài nhóm ghim tin của nhóm → 404 (không lộ sự tồn tại của tin)")
        void pinMessage_asNonMember_returns404() throws Exception {
            // FR-004, SC-005: từ chối người không phải thành viên. Dùng 404 thay vì
            // 403 để không lộ tin có tồn tại hay không — giữ đúng hành vi của DM.
            mvc.perform(put("/api/chat/messages/" + roomMessageId + "/pin")
                            .header("Authorization", "Bearer " + malloryToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isNotFound());

            assertThat(pinRepo.count()).isZero();
        }

        @Test
        @DisplayName("Ghim lại tin đã ghim → không thêm bản ghi ghim, không thêm dấu vết")
        void pinMessage_alreadyPinned_isIdempotent() throws Exception {
            // FR-005, SC-006
            pinRoomMessage(aliceToken, roomMessageId);
            pinRoomMessage(bobToken, roomMessageId);

            assertThat(pinRepo.count()).isEqualTo(1);
            assertThat(pinEventRepo.count()).isEqualTo(1);
        }

        @Test
        @DisplayName("Người ngoài nhóm xem danh sách ghim → 403 NOT_A_MEMBER")
        void listRoomPins_asNonMember_returns403() throws Exception {
            // FR-009, SC-005
            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + malloryToken))
                    .andExpect(status().isForbidden())
                    .andExpect(jsonPath("$.error").value("NOT_A_MEMBER"));
        }

        @Test
        @DisplayName("Danh sách ghim của nhóm sắp xếp ghim mới nhất trước, kèm tên người gửi")
        void listRoomPins_returnsItemsOrderedByPinnedAtDesc() throws Exception {
            // FR-008: sort theo pinnedAt giảm dần
            pinRoomMessage(aliceToken, roomMessageId);
            Thread.sleep(20);
            var second = saveRoomMessage(bobId, "nhớ mang laptop");
            pinRoomMessage(bobToken, second.getId());

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(2))
                    .andExpect(jsonPath("$.items[0].message.text").value("nhớ mang laptop"))
                    .andExpect(jsonPath("$.items[0].pinnedBy").value(bobId))
                    // Nhóm nhiều người gửi → banner cần tên người gửi, không suy ra được từ id nhóm
                    .andExpect(jsonPath("$.items[0].message.senderName").value("Bob"))
                    .andExpect(jsonPath("$.items[1].message.text").value("địa điểm họp: tầng 3"))
                    .andExpect(jsonPath("$.items[1].message.senderName").value("Alice"));
        }

        @Test
        @DisplayName("Ghim trong nhóm phát sự kiện lên kênh chat:room, KHÔNG phải kênh DM")
        void pinMessage_inRoom_publishesEventToRoomChannel() throws Exception {
            // FR-011: nếu resolve nhầm kênh thì mọi test khác vẫn xanh nhưng
            // thành viên khác sẽ không bao giờ nhận được cập nhật ghim.
            pinRoomMessage(aliceToken, roomMessageId);

            ArgumentCaptor<Object> payload = ArgumentCaptor.forClass(Object.class);
            verify(centrifugoClient, timeout(2000)).publish(eq(roomChannel), payload.capture());
            verify(centrifugoClient, never()).publish(eq(dmChannel), any());

            var node = json.valueToTree(payload.getValue());
            assertThat(node.get("type").asText()).isEqualTo("pin");
            assertThat(node.get("messageId").asText()).isEqualTo(roomMessageId);
            assertThat(node.get("actorId").asText()).isEqualTo(aliceId);
        }

        @Test
        @DisplayName("Thành viên đã xoá lịch sử trò chuyện vẫn nhận đủ tin ghim của nhóm")
        void listRoomPins_ignoresHistoryClearedAt() throws Exception {
            // FR-010a: ghim là trạng thái CHUNG — không lọc theo mốc ẩn riêng của
            // từng người, nếu không mỗi thành viên sẽ thấy một banner khác nhau.
            pinRoomMessage(aliceToken, roomMessageId);

            var bobMembership = memberRepo
                    .findById(new ConversationMemberEntity.Key(roomId, bobId)).orElseThrow();
            bobMembership.setHistoryClearedAt(Instant.now().plusSeconds(60));
            memberRepo.save(bobMembership);

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + bobToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.id").value(roomMessageId));
        }

        @Test
        @DisplayName("Ghim rồi bỏ ghim trong nhóm → 2 dấu vết với id khác nhau")
        void pinThenUnpin_logsTwoEventsWithDistinctIds() throws Exception {
            // FR-013, SC-008: client khử trùng lặp theo id nên id phải phân biệt
            pinRoomMessage(aliceToken, roomMessageId);
            mvc.perform(put("/api/chat/messages/" + roomMessageId + "/pin")
                            .header("Authorization", "Bearer " + bobToken)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":false}"))
                    .andExpect(status().isOk());

            var events = pinEventRepo.findAll();
            assertThat(events).hasSize(2);
            assertThat(events).extracting(MessagePinEventEntity::getId)
                    .as("mỗi dấu vết phải có id riêng để client khử trùng lặp")
                    .doesNotHaveDuplicates();
            assertThat(events).extracting(MessagePinEventEntity::getAction)
                    .containsExactlyInAnyOrder("pin", "unpin");
        }

        @Test
        @DisplayName("Danh sách ghim chỉ trả dấu vết nằm trong cửa sổ from/before")
        void listRoomPins_returnsPinEventsInWindow() throws Exception {
            // FR-014: client tải trang lịch sử nào thì lấy dấu vết của khoảng đó
            pinRoomMessage(aliceToken, roomMessageId);

            long farFuture = Instant.now().plusSeconds(3600).toEpochMilli();
            mvc.perform(get("/api/rooms/" + roomId + "/pins?from=" + farFuture)
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.events.length()")
                            .value(0));

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.events.length()").value(1))
                    .andExpect(jsonPath("$.events[0].action").value("pin"));
        }

        @Test
        @DisplayName("Nhóm ghim hơn 50 tin → chỉ trả 50 tin ghim mới nhất")
        void listRoomPins_capsAtFiftyMostRecent() throws Exception {
            // FR-008a, SC-010: ghim không bị chặn, chỉ danh sách trả về có trần
            String newestMessageId = null;
            for (int i = 0; i < 55; i++) {
                var msg = saveRoomMessage(aliceId, "tin số " + i);
                pinRoomMessage(aliceToken, msg.getId());
                newestMessageId = msg.getId();
            }

            assertThat(pinRepo.count()).as("mọi thao tác ghim đều thành công").isEqualTo(55);

            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(50))
                    .andExpect(jsonPath("$.items[0].message.id").value(newestMessageId));
        }

        @Test
        @DisplayName("Tin đang ghim bị xoá khỏi hệ thống → mục ghim mồ côi bị loại khỏi danh sách, không gây lỗi")
        void listRoomPins_skipsPinsPointingToDeletedMessage() throws Exception {
            // FR-010. Cơ chế quan trọng: V27 (partition messages) đã DROP FK
            // message_pins_message_id_fkey vì Postgres không cho FK trỏ tới bảng
            // partition. Không còn cascade ⇒ xoá tin để lại dòng ghim MỒ CÔI thật
            // trong DB, nên nhánh `msg == null` của service là lớp lọc bắt buộc
            // chứ không phải phòng thủ thừa.
            pinRoomMessage(aliceToken, roomMessageId);
            var survivor = saveRoomMessage(bobId, "tin còn lại");
            pinRoomMessage(bobToken, survivor.getId());

            messageRepo.deleteById(roomMessageId);

            assertThat(pinRepo.findById(roomMessageId))
                    .as("không còn FK cascade nên dòng ghim mồ côi vẫn nằm lại trong DB")
                    .isPresent();
            mvc.perform(get("/api/rooms/" + roomId + "/pins")
                            .header("Authorization", "Bearer " + aliceToken))
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.items.length()").value(1))
                    .andExpect(jsonPath("$.items[0].message.id").value(survivor.getId()));
        }

        @Nested
        @DisplayName("Chống spam ghim")
        class RateLimiting {

            @BeforeEach
            void enableRateLimit() {
                // Profile test tắt rate limit toàn cục; bật riêng cho nhóm test này.
                rateLimitInterceptor.setEnabled(true);
                rateLimiterRegistry.clear();
            }

            @AfterEach
            void disableRateLimit() {
                rateLimitInterceptor.setEnabled(false);
            }

            @Test
            @DisplayName("Vượt 30 thao tác ghim/bỏ ghim trong một phút → bị từ chối 429")
            void pinMessage_exceedingRateLimit_isRejected() throws Exception {
                // FR-006a, SC-009: một thành viên không được làm ngập dòng thời gian
                // và luồng realtime của cả nhóm.
                for (int i = 0; i < 30; i++) {
                    mvc.perform(put("/api/chat/messages/" + roomMessageId + "/pin")
                                    .header("Authorization", "Bearer " + aliceToken)
                                    .contentType(MediaType.APPLICATION_JSON)
                                    .content("{\"pinned\":true}"))
                            .andExpect(status().isOk());
                }

                mvc.perform(put("/api/chat/messages/" + roomMessageId + "/pin")
                                .header("Authorization", "Bearer " + aliceToken)
                                .contentType(MediaType.APPLICATION_JSON)
                                .content("{\"pinned\":true}"))
                        .andExpect(status().isTooManyRequests());
            }
        }

        private MessageEntity saveRoomMessage(String senderId, String text) {
            return messageRepo.save(new MessageEntity(
                    "m_" + shortId(), roomId, senderId, null, "text", text, Instant.now()));
        }

        private void pinRoomMessage(String token, String targetMessageId) throws Exception {
            mvc.perform(put("/api/chat/messages/" + targetMessageId + "/pin")
                            .header("Authorization", "Bearer " + token)
                            .contentType(MediaType.APPLICATION_JSON)
                            .content("{\"pinned\":true}"))
                    .andExpect(status().isOk());
        }
    }

    private void pin(String token) throws Exception {
        mvc.perform(put("/api/chat/messages/" + messageId + "/pin")
                        .header("Authorization", "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"pinned\":true}"))
                .andExpect(status().isOk());
    }

    private UserEntity saveUser(String username, String displayName) {
        var id = "u_" + shortId();
        return userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private static String shortId() {
        return UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }
}
