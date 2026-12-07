package com.example.chat.chat.message;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmDtos;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

import java.time.Duration;
import java.time.Instant;
import java.util.List;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Tra tin theo id dựa vào bất biến "thời điểm trong ULID của id ≈ created_at" để chỉ chạm
 * một phân vùng tháng (rà soát DB 2026-09-26). Bất biến bị phá thì lối đọc phải vẫn tìm
 * ra tin — chậm hơn — chứ không trả "không tìm thấy" sai.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Tra tin nhắn theo id (MessageLookupByIdIT)")
class MessageLookupByIdIT {

    private static final Duration FAR_BEYOND_TOLERANCE = Duration.ofHours(2);

    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageService messageService;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String senderId;
    private String dmId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "mlb");
        senderId = users.create("sender");
        dmId = dmProvisioning.getOrCreate(senderId, users.create("peer")).getId();
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Test
    @DisplayName("Tin có created_at lệch xa thời điểm trong ULID → jdbcFindById / ForShare vẫn tìm ra")
    void findById_createdAtDriftsFromUlid_stillFindsMessage() {
        // given
        String driftedId = saveDriftedMessage();

        // when / then
        assertThat(messageRepo.jdbcFindById(driftedId)).isPresent();
        assertThat(messageRepo.jdbcFindByIdForShare(driftedId)).isPresent();
    }

    @Test
    @DisplayName("Lô id có tin lệch lẫn tin bình thường → jdbcFindAllById trả đủ cả hai")
    void findAllById_mixedDriftedAndNormal_returnsBoth() {
        // given
        String driftedId = saveDriftedMessage();
        String normalId = send("tin bình thường");

        // when
        var found = messageRepo.jdbcFindAllById(List.of(driftedId, normalId));

        // then
        assertThat(found).extracting(MessageEntity::getId).containsExactlyInAnyOrder(driftedId, normalId);
    }

    @Test
    @DisplayName("Tin gửi qua luồng gửi tin chính → created_at nằm sát thời điểm trong ULID của id")
    void sentMessage_keepsUlidCreatedAtInvariant() {
        // when
        String messageId = send("kiểm bất biến");

        // then
        var message = messageRepo.jdbcFindById(messageId).orElseThrow();
        Instant ulidTime = Instant.ofEpochMilli(ulidMillisOf(messageId));
        assertThat(Duration.between(ulidTime, message.getCreatedAt()).abs())
                .as("id và created_at phải lấy cùng lúc")
                .isLessThan(Duration.ofSeconds(5));
    }

    /** Id sinh bây giờ nhưng created_at lùi 2 giờ — vượt xa khoảng ±30 phút lúc tra. */
    private String saveDriftedMessage() {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), dmId, senderId, null,
                MessageContentType.TEXT, "tin lệch mốc", Instant.now().minus(FAR_BEYOND_TOLERANCE));
        messageRepo.jdbcSave(message);
        return message.getId();
    }

    private String send(String text) {
        var request = new DmDtos.SendMessageRequest(
                text, null, null, null, null, null, null, null, null, null, null);
        return messageService.persist(dmId, senderId, request).message().getId();
    }

    private static long ulidMillisOf(String messageId) {
        String alphabet = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
        long millis = 0;
        for (char c : messageId.substring("m_".length(), "m_".length() + 10).toUpperCase().toCharArray()) {
            millis = (millis << 5) | alphabet.indexOf(c);
        }
        return millis;
    }
}
