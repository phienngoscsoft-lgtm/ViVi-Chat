package com.example.chat.chat.linkpreview;

import com.example.chat.centrifugo.CentrifugoClient;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageMetadata;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.recall.RecallService;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.TaggedTestUsers;
import com.example.chat.user.UserJpaRepository;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import reactor.core.publisher.Mono;

import java.time.Instant;
import java.util.Map;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

/**
 * Gắn link preview vào tin nhắn — bước chạy NỀN, sau khi tin đã gửi, nên luôn có
 * thể chạy chồng lên thao tác của người dùng. Rà soát DB 2026-09-26 (P3): bước
 * này từng đọc cả dòng rồi upsert đè cả dòng, làm tin vừa thu hồi hiện lại.
 */
@SpringBootTest
@ActiveProfiles("test")
@DisplayName("Lưu link preview (LinkPreviewPersistIT)")
class LinkPreviewPersistIT {

    private static final LinkPreviewDtos.LinkPreviewMetadata PREVIEW =
            new LinkPreviewDtos.LinkPreviewMetadata("Tiêu đề", "Mô tả", "https://x.io/a.png", "x.io");

    @Autowired private LinkPreviewService linkPreviewService;
    @Autowired private MessageRepository messageRepo;
    @Autowired private RecallService recallService;
    @Autowired private DmProvisioningService dmProvisioning;
    @Autowired private UserJpaRepository userJpa;
    @Autowired private JdbcTemplate jdbc;

    @MockBean private CentrifugoClient centrifugoClient;

    private TaggedTestUsers users;
    private String senderId;
    private String conversationId;

    @BeforeEach
    void setUp() {
        users = new TaggedTestUsers(userJpa, jdbc, "lpp");
        when(centrifugoClient.publish(any(), any())).thenReturn(Mono.just(Map.of()));
        senderId = users.create("sender");
        conversationId = dmProvisioning.getOrCreate(senderId, users.create("peer")).getId();
    }

    @AfterEach
    void tearDown() {
        users.deleteAll();
    }

    @Nested
    @DisplayName("Tin còn sống")
    class LiveMessage {

        @Test
        @DisplayName("Gắn preview vào metadata, giữ nguyên nội dung tin và các khoá metadata khác")
        void persist_liveMessage_mergesPreviewAndKeepsOtherFields() {
            // given — tin có sẵn một khoá metadata khác (tên tệp) để chắc preview GỘP chứ không thay
            var metadata = new MessageMetadata();
            metadata.setAttachmentName("bao-cao.pdf");
            String messageId = saveMessage("xem https://x.io", metadata);

            // when
            boolean attached = linkPreviewService.persist(messageId, PREVIEW);

            // then
            assertThat(attached).isTrue();
            var saved = messageRepo.jdbcFindById(messageId).orElseThrow();
            assertThat(saved.getLinkTitle()).isEqualTo("Tiêu đề");
            assertThat(saved.getText()).isEqualTo("xem https://x.io");
            assertThat(saved.getAttachmentName()).as("khoá metadata cũ không bị ghi đè").isEqualTo("bao-cao.pdf");
        }
    }

    @Nested
    @DisplayName("Tin đã thu hồi")
    class RecalledMessage {

        @Test
        @DisplayName("Tin thu hồi từ trước khi preview chạy → bỏ qua, không gắn preview")
        void persist_alreadyRecalledMessage_skips() {
            // given
            String messageId = saveMessage("bí mật https://x.io", null);
            recallService.recall(senderId, messageId);

            // when
            boolean attached = linkPreviewService.persist(messageId, PREVIEW);

            // then
            assertThat(attached).isFalse();
            assertThat(messageRepo.jdbcFindById(messageId).orElseThrow().getLinkTitle()).isNull();
        }

        @Test
        // P3: bước preview đã đọc tin (lúc chưa thu hồi) thì người gửi thu hồi — lệnh ghi sau không được hồi sinh nội dung
        @DisplayName("Tin bị thu hồi SAU khi bước preview đã đọc → không hồi sinh nội dung, không gắn preview")
        void mergeMetadata_messageRecalledAfterRead_leavesMessageRecalled() {
            // given — bước preview đọc tin khi tin còn sống
            String messageId = saveMessage("bí mật https://x.io", null);
            MessageEntity readBeforeRecall = messageRepo.jdbcFindById(messageId).orElseThrow();
            recallService.recall(senderId, messageId);

            // when — ghi preview dựa trên lần đọc cũ
            var patch = new MessageMetadata();
            patch.setLinkTitle("Tiêu đề");
            boolean merged = messageRepo.jdbcMergeMetadataIfLive(
                    messageId, readBeforeRecall.getCreatedAt(), patch);

            // then
            assertThat(merged).isFalse();
            var current = messageRepo.jdbcFindById(messageId).orElseThrow();
            assertThat(current.isRecalled()).as("tin vẫn ở trạng thái thu hồi").isTrue();
            assertThat(current.getText()).as("nội dung đã thu hồi không quay lại").isNull();
            assertThat(current.getLinkTitle()).isNull();
        }
    }

    private String saveMessage(String text, MessageMetadata metadata) {
        var message = new MessageEntity("m_" + UlidCreator.nextUlid(), conversationId,
                senderId, null, "text", text, Instant.now());
        message.setMetadata(metadata);
        messageRepo.jdbcSave(message);
        return message.getId();
    }
}
