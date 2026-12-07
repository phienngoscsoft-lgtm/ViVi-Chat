package com.example.chat.chat.room;

import com.example.chat.auth.AppJwtService;
import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.appointment.AppointmentEntity;
import com.example.chat.chat.appointment.AppointmentRepository;
import com.example.chat.chat.bookmark.MessageBookmarkEntity;
import com.example.chat.chat.bookmark.MessageBookmarkRepository;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.pin.MessagePinEntity;
import com.example.chat.chat.pin.MessagePinEventRepository;
import com.example.chat.chat.pin.MessagePinRepository;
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
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.timeout;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * IT cho DELETE /api/rooms/{id} — "Giải tán nhóm".
 *
 * <p>Trọng tâm không phải cờ {@code deleted_at} (đã cover ở
 * {@link RoomMemberManagementIT}) mà là LỜI HỨA của hộp thoại xác nhận: mời mọi
 * người rời nhóm, xoá tin nhắn, không khôi phục được. Mỗi test dưới đây đóng một
 * lối mà nội dung nhóm còn có thể rò ra sau khi nhóm đã biến mất.
 */
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class RoomDissolveIT {

    @Autowired private MockMvc mvc;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private AppJwtService jwt;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageBookmarkRepository bookmarkRepo;
    @Autowired private MessagePinRepository pinRepo;
    @Autowired private MessagePinEventRepository pinEventRepo;
    @Autowired private AppointmentRepository appointmentRepo;

    @MockBean private CentrifugoClient centrifugoClient;

    private UserEntity owner;
    private UserEntity member;
    private String ownerToken;
    private String memberToken;
    private String roomId;

    @BeforeEach
    void setUp() {
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));

        appointmentRepo.deleteAll();
        bookmarkRepo.deleteAll();
        pinEventRepo.deleteAll();
        pinRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        owner = saveUser("owner_dissolve", "Trưởng nhóm");
        member = saveUser("member_dissolve", "Thành viên");
        ownerToken = jwt.issue(owner.getId(), owner.getUsername());
        memberToken = jwt.issue(member.getId(), member.getUsername());

        var now = Instant.now();
        var room = new ConversationEntity(newId("c_"), ConversationEntity.TYPE_ROOM,
                null, "Nhóm sắp giải tán", owner.getId(), now);
        conversationRepo.save(room);
        roomId = room.getId();
        memberRepo.save(new ConversationMemberEntity(roomId, owner.getId(), "admin", now));
        memberRepo.save(new ConversationMemberEntity(roomId, member.getId(), "member", now));
    }

    @Nested
    @DisplayName("Nội dung nhóm sau khi giải tán")
    class ContentCleanup {

        @Test
        @DisplayName("Tin nhắn trong nhóm bị xoá mềm")
        void dissolve_softDeletesMessages() throws Exception {
            // given
            var message = seedMessage("hẹn 7h tối nhé");

            // when
            dissolveAsOwner();

            // then
            assertThat(messageRepo.jdbcFindById(message.getId()).orElseThrow().getDeletedAt())
                    .as("tin nhắn của nhóm đã giải tán phải mang mốc xoá")
                    .isNotNull();
        }

        @Test
        @DisplayName("Đánh dấu (tin nhắn quan trọng) của thành viên bị gỡ — không còn lối đọc ngược vào nhóm")
        void dissolve_removesBookmarksOfAllMembers() throws Exception {
            // given — thành viên đã đánh dấu một tin trong nhóm
            var message = seedMessage("số tài khoản 123");
            bookmarkRepo.save(new MessageBookmarkEntity(
                    member.getId(), message.getId(), Instant.now()));

            // when
            dissolveAsOwner();

            // then
            assertThat(bookmarkRepo.existsByIdUserIdAndIdMessageId(
                    member.getId(), message.getId())).isFalse();
        }

        @Test
        @DisplayName("Ghim của nhóm bị gỡ")
        void dissolve_removesPins() throws Exception {
            // given
            var message = seedMessage("nội quy nhóm");
            pinRepo.save(new MessagePinEntity(
                    message.getId(), roomId, owner.getId(), Instant.now()));

            // when
            dissolveAsOwner();

            // then
            assertThat(pinRepo.findByConversationIdOrderByPinnedAtDesc(roomId)).isEmpty();
        }

        @Test
        @DisplayName("Nhắc hẹn đang hoạt động bị huỷ — không còn đẩy push cho nhóm đã biến mất")
        void dissolve_cancelsActiveAppointments() throws Exception {
            // given — nhắc hẹn sắp tới giờ; bộ hẹn giờ quét theo trạng thái, không theo hội thoại
            var appointment = appointmentRepo.save(new AppointmentEntity(
                    newId("ap_"), roomId, owner.getId(), "Họp nhóm",
                    Instant.now().plus(1, ChronoUnit.HOURS), "none", "active",
                    true, Instant.now(), Instant.now()));

            // when
            dissolveAsOwner();

            // then
            assertThat(appointmentRepo.findById(appointment.getId()).orElseThrow().getStatus())
                    .isEqualTo("cancelled");
        }
    }

    @Nested
    @DisplayName("Thành viên còn lại")
    class RemainingMembers {

        @Test
        @DisplayName("Thành viên mở lại nhóm → 404 (không phải 403) vì nhóm không còn tồn tại")
        void member_cannotOpenDissolvedRoom() throws Exception {
            dissolveAsOwner();

            mvc.perform(get("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + memberToken))
                    .andExpect(status().isNotFound());
        }

        @Test
        @DisplayName("Sự kiện room.deleted bắn cả lên kênh cá nhân của từng thành viên")
        void dissolve_notifiesEveryMemberPersonalChannel() throws Exception {
            dissolveAsOwner();

            // Kênh cá nhân, không chỉ kênh nhóm: người đang ở màn danh sách hội
            // thoại chưa chắc đã đăng ký kênh nhóm.
            verify(centrifugoClient, timeout(3000)).publish(
                    eq("system:" + member.getId()),
                    argThat(payload -> payload instanceof Map<?, ?> map
                            && "room.deleted".equals(map.get("type"))
                            && roomId.equals(map.get("roomId"))));
        }

        @Test
        @DisplayName("Trưởng nhóm giải tán lần thứ hai → 404, không giải tán lại được")
        void dissolveTwice_returns404() throws Exception {
            dissolveAsOwner();

            mvc.perform(delete("/api/rooms/" + roomId)
                            .header("Authorization", "Bearer " + ownerToken))
                    .andExpect(status().isNotFound());
        }
    }

    // ── helpers ──────────────────────────────────────────────────────────

    private void dissolveAsOwner() throws Exception {
        mvc.perform(delete("/api/rooms/" + roomId)
                        .header("Authorization", "Bearer " + ownerToken))
                .andExpect(status().isNoContent());
    }

    private MessageEntity seedMessage(String text) {
        return messageRepo.save(new MessageEntity(
                newId("m_"), roomId, owner.getId(), null, "text", text, Instant.now()));
    }

    private UserEntity saveUser(String username, String displayName) {
        return userJpa.save(new UserEntity(newId("u_"), username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
    }

    private static String newId(String prefix) {
        return prefix + UUID.randomUUID().toString().replace("-", "").substring(0, 16);
    }
}
