package com.example.chat.chat.mydocuments;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.forward.MessageForwardBatchRepository;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Feature 030 — Tính độc lập của nội dung đã lưu.
 *
 * <p>Đây là lời hứa trung tâm của tính năng (FR-009): người dùng cất một thứ đi
 * thì nó còn đó, bất kể chuyện gì xảy ra với bản gốc. Hỏng lời hứa này thì kho
 * mất ý nghĩa, mà lại hỏng âm thầm — nên có test riêng.
 */
@SpringBootTest
@ActiveProfiles("test")
class MyDocumentsSaveServiceTest {

    @Autowired private MyDocumentsSaveService saveService;
    @Autowired private MessageRepository messageRepo;
    @Autowired private MessageForwardBatchRepository batchRepo;
    @Autowired private ConversationRepository conversationRepo;
    @Autowired private ConversationMemberRepository memberRepo;
    @Autowired private UserJpaRepository userJpa;

    @MockBean private CentrifugoClient centrifugoClient;

    private String aliceId;
    private String bobId;
    private ConversationEntity dmAliceBob;

    @BeforeEach
    void setUp() {
        batchRepo.deleteAll();
        messageRepo.deleteAll();
        memberRepo.deleteAll();
        conversationRepo.deleteAll();
        userJpa.deleteAll();

        aliceId = saveUser("alice", "Alice");
        bobId = saveUser("bob", "Bob");
        dmAliceBob = saveDm(aliceId, bobId);

        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
    }

    @Test
    // FR-009: tin gốc bị thu hồi không làm thay đổi bản đã lưu
    @DisplayName("Thu hồi tin gốc sau khi lưu → bản trong kho giữ nguyên nội dung")
    void shouldKeepSavedCopyIntact_whenSourceMessageRecalled() {
        // given — Bob gửi, Alice lưu vào kho
        var source = seedMessage(dmAliceBob, bobId, "mã OTP dự phòng", MessageContentType.TEXT);
        saveService.save(aliceId, new MyDocumentsDtos.SaveRequest(
                List.of(source.getId()), "batch-recall-test"));
        var savedCopy = onlyStoredCopy();

        // when — tin gốc bị thu hồi
        source.setRecalledAt(Instant.now());
        messageRepo.save(source);

        // then — bản trong kho không đổi
        var reloaded = storedCopies().stream()
                .filter(m -> savedCopy.getId().equals(m.getId()))
                .findFirst()
                .orElseThrow(() -> new AssertionError("bản đã lưu biến mất khỏi kho"));
        assertThat(reloaded.isRecalled()).as("bản đã lưu không bị thu hồi lây").isFalse();
        assertThat(reloaded.getText()).isEqualTo("mã OTP dự phòng");
    }

    @Test
    // FR-010: không nhân bản file trên storage — bản sao trỏ cùng attachment
    @DisplayName("Lưu tin có tệp → bản sao dùng chung attachment với tin gốc, không tạo file mới")
    void shouldShareAttachment_whenSavingMessageWithFile() {
        var source = seedMessage(dmAliceBob, bobId, "hop-dong.pdf", MessageContentType.FILE);
        source.setAttachmentId("att_shared_001");
        source.setAttachmentObjectKey("file/2026/08/hop-dong.pdf");
        source.setAttachmentName("hop-dong.pdf");
        source.setAttachmentMime("application/pdf");
        source.setAttachmentSize(13_900_000L);
        messageRepo.save(source);

        saveService.save(aliceId, new MyDocumentsDtos.SaveRequest(
                List.of(source.getId()), "batch-file-test"));

        var savedCopy = onlyStoredCopy();
        assertThat(savedCopy.getAttachmentId())
                .as("dùng chung attachment row, không nhân bản byte trên storage")
                .isEqualTo("att_shared_001");
        assertThat(savedCopy.getAttachmentObjectKey())
                .isEqualTo("file/2026/08/hop-dong.pdf");
        assertThat(savedCopy.getAttachmentName()).isEqualTo("hop-dong.pdf");
    }

    @Test
    // FR-008: lưu lại lần nữa với batch id mới thì kho có thêm một mục
    @DisplayName("Lưu lại cùng tin với clientBatchId mới → kho có thêm một mục")
    void shouldAddAnotherItem_whenSavingSameMessageWithNewBatchId() {
        var source = seedMessage(dmAliceBob, bobId, "lưu hai lần", MessageContentType.TEXT);

        saveService.save(aliceId, new MyDocumentsDtos.SaveRequest(
                List.of(source.getId()), "batch-1"));
        saveService.save(aliceId, new MyDocumentsDtos.SaveRequest(
                List.of(source.getId()), "batch-2"));

        assertThat(storedCopies()).hasSize(2);
    }

    // --- helpers ---

    private MessageEntity onlyStoredCopy() {
        var copies = storedCopies();
        assertThat(copies).hasSize(1);
        return copies.get(0);
    }

    private List<MessageEntity> storedCopies() {
        var store = conversationRepo.findAll().stream()
                .filter(ConversationEntity::isSelf)
                .findFirst()
                .orElseThrow(() -> new AssertionError("chưa có kho cá nhân nào được tạo"));
        return messageRepo.findAll().stream()
                .filter(m -> store.getId().equals(m.getConversationId()))
                .toList();
    }

    private String saveUser(String username, String displayName) {
        var id = "u_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
        userJpa.save(new UserEntity(id, username,
                "$2a$10$dummyhashforditests000000000000000000000000000000000",
                displayName, Instant.now()));
        return id;
    }

    private ConversationEntity saveDm(String a, String b) {
        var dmKey = a.compareTo(b) <= 0 ? a + "_" + b : b + "_" + a;
        var conv = new ConversationEntity(
                "c_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                ConversationEntity.TYPE_DM, dmKey, null, a, Instant.now());
        conversationRepo.save(conv);
        memberRepo.save(new ConversationMemberEntity(conv.getId(), a, "member", Instant.now()));
        memberRepo.save(new ConversationMemberEntity(conv.getId(), b, "member", Instant.now()));
        return conv;
    }

    private MessageEntity seedMessage(ConversationEntity conv, String senderId,
                                      String text, String contentType) {
        var message = new MessageEntity(
                "m_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16),
                conv.getId(), senderId, null, contentType, text, Instant.now());
        return messageRepo.save(message);
    }
}
