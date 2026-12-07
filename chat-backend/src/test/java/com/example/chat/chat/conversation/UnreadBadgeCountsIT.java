package com.example.chat.chat.conversation;

import com.example.chat.chat.dm.ChannelNames;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Hai con số chưa đọc mà push mang theo ({@code unreadBadgeCountsFor}): tổng để đặt lên
 * icon app, và số của riêng hội thoại để gắn vào thông báo của nó. App tự tính lại tổng
 * lúc đang mở, nên hai phía phải đếm cùng một luật — lệch nhau thì số trên icon nhảy
 * qua lại giữa hai giá trị.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Số tin chưa đọc mà push mang theo")
class UnreadBadgeCountsIT {

    private static final Duration ONE_HOUR = Duration.ofHours(1);

    @Autowired private ConversationSummaryRepository summaryRepo;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private MessageRepository messageRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private JdbcTemplate jdbc;

    private String aliceId;

    @BeforeEach
    void setUp() {
        deleteAllChatData();
        aliceId = saveUser("alice").getId();
    }

    /** Dọn cả sau test: hội thoại còn sót giữ khoá ngoại tới users, làm vỡ test class chạy sau. */
    @AfterEach
    void tearDown() {
        deleteAllChatData();
    }

    @Nested
    @DisplayName("Tổng — hội thoại đang bật thông báo")
    class NotMuted {

        @Test
        @DisplayName("Hai hội thoại có tin đến chưa đọc → tổng là số tin của cả hai")
        void shouldSumUnreadOfEveryConversation_whenNoneIsMuted() {
            String withBob = seedDmWithInboundMessages("bob", 2);
            String withCarol = seedDmWithInboundMessages("carol", 3);

            int badgeTotal = summaryRepo.unreadBadgeCountsFor(aliceId, null).getTotal();

            assertThat(badgeTotal)
                    .as("2 tin ở %s + 3 tin ở %s", withBob, withCarol)
                    .isEqualTo(5);
        }
    }

    @Nested
    @DisplayName("Tổng — hội thoại đang tắt thông báo")
    class Muted {

        @Test
        @DisplayName("Tin chưa đọc của hội thoại đang tắt thông báo → không góp vào tổng")
        void shouldLeaveOutConversation_whenMutedUntilFuture() {
            seedDmWithInboundMessages("bob", 2);
            String mutedConversationId = seedDmWithInboundMessages("carol", 3);
            muteUntil(mutedConversationId, Instant.now().plus(ONE_HOUR));

            int badgeTotal = summaryRepo.unreadBadgeCountsFor(aliceId, null).getTotal();

            assertThat(badgeTotal)
                    .as("chỉ còn 2 tin của hội thoại không tắt thông báo")
                    .isEqualTo(2);
        }

        @Test
        @DisplayName("Thời hạn tắt thông báo đã qua → tin chưa đọc được tính lại")
        void shouldCountConversationAgain_whenMuteHasExpired() {
            String conversationId = seedDmWithInboundMessages("bob", 2);
            muteUntil(conversationId, Instant.now().minus(ONE_HOUR));

            int badgeTotal = summaryRepo.unreadBadgeCountsFor(aliceId, null).getTotal();

            assertThat(badgeTotal).isEqualTo(2);
        }
    }

    @Nested
    @DisplayName("Số của riêng hội thoại mà push nói tới")
    class InConversation {

        @Test
        @DisplayName("Hai hội thoại có tin chưa đọc → trả đúng số của hội thoại được hỏi, tổng vẫn là của cả hai")
        void shouldReturnCountOfAskedConversation_whenSeveralHaveUnread() {
            seedDmWithInboundMessages("bob", 2);
            String withCarol = seedDmWithInboundMessages("carol", 3);

            UnreadBadgeCounts counts = summaryRepo.unreadBadgeCountsFor(aliceId, withCarol);

            assertThat(counts.getInConversation()).as("số gắn vào thông báo của hội thoại với Carol").isEqualTo(3);
            assertThat(counts.getTotal()).as("số đặt lên icon app").isEqualTo(5);
        }

        @Test
        @DisplayName("Push không gắn với hội thoại nào (conversationId null) → số của hội thoại là 0")
        void shouldReturnZero_whenNoConversationAsked() {
            seedDmWithInboundMessages("bob", 2);

            UnreadBadgeCounts counts = summaryRepo.unreadBadgeCountsFor(aliceId, null);

            assertThat(counts.getInConversation()).isZero();
        }

        @Test
        @DisplayName("Hội thoại được hỏi đang tắt thông báo (push nhắc tên) → 0, để thông báo tự tính là một mục")
        void shouldReturnZero_whenAskedConversationIsMuted() {
            String mutedConversationId = seedDmWithInboundMessages("bob", 4);
            muteUntil(mutedConversationId, Instant.now().plus(ONE_HOUR));

            UnreadBadgeCounts counts = summaryRepo.unreadBadgeCountsFor(aliceId, mutedConversationId);

            assertThat(counts.getInConversation()).isZero();
        }

        @Test
        @DisplayName("Người nhận chưa có hội thoại nào → cả hai số là 0, không lỗi")
        void shouldReturnZeros_whenUserHasNoConversation() {
            UnreadBadgeCounts counts = summaryRepo.unreadBadgeCountsFor(aliceId, "c_khong_ton_tai");

            assertThat(counts.getTotal()).isZero();
            assertThat(counts.getInConversation()).isZero();
        }
    }

    private void deleteAllChatData() {
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();
    }

    private UserEntity saveUser(String username) {
        return userJpa.save(new UserEntity(newId("u_"), username,
                "$2a$10$dummyhashforbadgetests000000000000000000000000000000",
                username, Instant.now()));
    }

    /** DM Alice ↔ {@code peerUsername} với {@code inboundCount} tin do đối phương gửi, Alice chưa đọc. */
    private String seedDmWithInboundMessages(String peerUsername, int inboundCount) {
        String peerId = saveUser(peerUsername).getId();
        Instant createdAt = Instant.now().minus(ONE_HOUR);
        var conversation = conversationRepo.save(new ConversationEntity(
                newId("c_"), ConversationEntity.TYPE_DM, ChannelNames.dmKey(aliceId, peerId),
                null, aliceId, createdAt));
        memberRepo.save(new ConversationMemberEntity(conversation.getId(), aliceId, "member", createdAt));
        memberRepo.save(new ConversationMemberEntity(conversation.getId(), peerId, "member", createdAt));

        for (int i = 0; i < inboundCount; i++) {
            Instant sentAt = createdAt.plusSeconds(60L * (i + 1));
            var message = messageRepo.save(new MessageEntity(
                    newId("m_"), conversation.getId(), peerId, null, "text", "tin " + i, sentAt));
            // created_at do DB gán lúc insert; đặt lại để thứ tự tin không phụ thuộc tốc độ chạy test.
            jdbc.update("UPDATE messages SET created_at = ? WHERE id = ?",
                    Timestamp.from(sentAt), message.getId());
        }
        return conversation.getId();
    }

    private void muteUntil(String conversationId, Instant mutedUntil) {
        jdbc.update("UPDATE conversation_members SET muted_until = ? WHERE conversation_id = ? AND user_id = ?",
                Timestamp.from(mutedUntil), conversationId, aliceId);
    }

    private static String newId(String prefix) {
        return prefix + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }
}
