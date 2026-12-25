package com.example.chat.chat.forward;

import com.example.chat.chat.conversation.ConversationEntity;
import com.example.chat.chat.conversation.ConversationMemberEntity;
import com.example.chat.chat.conversation.ConversationMemberRepository;
import com.example.chat.chat.conversation.ConversationRepository;
import com.example.chat.chat.dm.DmProvisioningService;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.message.MessageRepository;
import com.example.chat.chat.message.MessageService;
import com.example.chat.chat.message.format.MessageTextFormat;
import com.example.chat.chat.room.RoomAccessGuard;
import com.example.chat.chat.room.settings.RoomHistoryVisibility;
import com.example.chat.common.outbox.OutboxService;
import com.example.chat.config.AppProperties;
import com.example.chat.user.User;
import com.example.chat.user.UserRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Answers;
import org.mockito.ArgumentCaptor;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/** Lựa chọn "Đính kèm mô tả" khi chuyển tiếp — phần luật, không cần DB. */
@ExtendWith(MockitoExtension.class)
class ForwardServiceCaptionTest {

    private static final String CALLER_ID = "u_alice";
    private static final String RECIPIENT_ID = "u_carol";
    private static final String SOURCE_CONVERSATION_ID = "c_source";
    private static final String CAPTION = "Bảng giá mới https://example.com/gia";

    @Mock private MessageRepository messageRepo;
    @Mock private ConversationRepository conversationRepo;
    @Mock private ConversationMemberRepository memberRepo;
    @Mock private UserRepository userRepo;
    @Mock private MessageForwardBatchRepository batchRepo;
    @Mock private OutboxService outboxService;
    @Mock private MessageService messageService;
    @Mock(answer = Answers.RETURNS_DEEP_STUBS) private AppProperties props;
    @Mock private DmProvisioningService dmProvisioning;
    @Mock private RoomAccessGuard roomAccessGuard;
    @Mock private RoomHistoryVisibility historyVisibility;

    private final ObjectMapper objectMapper = new ObjectMapper();
    private ForwardService forwardService;

    @BeforeEach
    void setUp() {
        forwardService = new ForwardService(messageRepo, conversationRepo, memberRepo, userRepo,
                batchRepo, outboxService, objectMapper, messageService, props, dmProvisioning,
                roomAccessGuard, historyVisibility);

        when(props.messageActions().forward().maxMessagesPerBatch()).thenReturn(20);
        when(props.messageActions().forward().maxRecipientsPerBatch()).thenReturn(10);
        when(userRepo.findById(RECIPIENT_ID)).thenReturn(Optional.of(mock(User.class)));
        when(memberRepo.findById(new ConversationMemberEntity.Key(SOURCE_CONVERSATION_ID, CALLER_ID)))
                .thenReturn(Optional.of(new ConversationMemberEntity(
                        SOURCE_CONVERSATION_ID, CALLER_ID, "member", Instant.now())));
        when(dmProvisioning.getOrCreate(CALLER_ID, RECIPIENT_ID)).thenReturn(new ConversationEntity(
                "c_target", "dm", "u_alice_u_carol", null, CALLER_ID, Instant.now()));
    }

    @Test
    @DisplayName("Tắt đính kèm mô tả với ảnh kèm chữ → chỉ gửi ảnh, bỏ chữ + định dạng + thẻ link")
    void shouldDropCaption_whenCaptionExcluded() throws Exception {
        var forwarded = forward(captionedImage(), ", \"includeCaption\": false");

        assertThat(forwarded.getContentType()).isEqualTo("image");
        assertThat(forwarded.getAttachmentUrl()).isEqualTo("https://cdn.example.com/bang-gia.jpg");
        assertThat(forwarded.getText()).isNull();
        assertThat(forwarded.getTextFormat()).isNull();
        assertThat(forwarded.isHasUrl()).isFalse();
        assertThat(forwarded.getFirstUrl()).isNull();
        assertThat(forwarded.getLinkTitle()).isNull();
    }

    @Test
    @DisplayName("Bật đính kèm mô tả với ảnh kèm chữ → gửi cả ảnh lẫn chữ, định dạng, thẻ link")
    void shouldKeepCaption_whenCaptionIncluded() throws Exception {
        assertCaptionKept(forward(captionedImage(), ", \"includeCaption\": true"));
    }

    @Test
    @DisplayName("App cũ không gửi includeCaption → vẫn gửi kèm chữ như trước")
    void shouldKeepCaption_whenFieldMissing() throws Exception {
        assertCaptionKept(forward(captionedImage(), ""));
    }

    @Test
    @DisplayName("Tắt đính kèm mô tả với tin chỉ có chữ → vẫn gửi nguyên văn, không tạo tin rỗng")
    void shouldKeepText_whenMessageHasNoAttachment() throws Exception {
        var textMessage = new MessageEntity("m_text", SOURCE_CONVERSATION_ID, "u_bob", null,
                "text", "hẹn 9h sáng mai", Instant.now());

        var forwarded = forward(textMessage, ", \"includeCaption\": false");

        assertThat(forwarded.getText()).isEqualTo("hẹn 9h sáng mai");
    }

    private static void assertCaptionKept(MessageEntity forwarded) {
        assertThat(forwarded.getAttachmentUrl()).isEqualTo("https://cdn.example.com/bang-gia.jpg");
        assertThat(forwarded.getText()).isEqualTo(CAPTION);
        assertThat(forwarded.getTextFormat()).isEqualTo(MessageTextFormat.keepLiteralDelimiters());
        assertThat(forwarded.getFirstUrl()).isEqualTo("https://example.com/gia");
        assertThat(forwarded.getLinkTitle()).isEqualTo("Bảng giá");
    }

    private static MessageEntity captionedImage() {
        var image = new MessageEntity("m_image", SOURCE_CONVERSATION_ID, "u_bob", null,
                "image", CAPTION, Instant.now());
        image.setAttachmentUrl("https://cdn.example.com/bang-gia.jpg");
        image.setAttachmentMime("image/jpeg");
        image.setTextFormat(MessageTextFormat.keepLiteralDelimiters());
        image.setHasUrl(true);
        image.setFirstUrl("https://example.com/gia");
        image.setLinkTitle("Bảng giá");
        return image;
    }

    /** Đi từ JSON để kiểm luôn cách đọc field, kể cả khi app cũ không gửi. */
    private MessageEntity forward(MessageEntity source, String extraJsonFields) throws Exception {
        when(messageRepo.jdbcFindAllById(any())).thenReturn(List.of(source));
        var request = objectMapper.readValue("""
                { "messageIds": ["%s"], "recipientUserIds": ["%s"], "clientBatchId": "fwd-1"%s }
                """.formatted(source.getId(), RECIPIENT_ID, extraJsonFields),
                ForwardDtos.ForwardRequest.class);

        forwardService.forward(CALLER_ID, request);

        var saved = ArgumentCaptor.forClass(MessageEntity.class);
        verify(messageRepo).jdbcSave(saved.capture());
        return saved.getValue();
    }
}
