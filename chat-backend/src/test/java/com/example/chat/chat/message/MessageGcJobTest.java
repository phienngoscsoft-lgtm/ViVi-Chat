package com.example.chat.chat.message;

import com.example.chat.chat.attachment.AttachmentEntity;
import com.example.chat.chat.attachment.AttachmentReferenceCleaner;
import com.example.chat.chat.attachment.AttachmentRepository;
import com.example.chat.chat.attachment.StorageClient;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

import java.time.Duration;
import java.time.Instant;
import java.util.Collections;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.*;

class MessageGcJobTest {

    /** Lớn hơn số tin mỗi test tạo ra — các test một lô không đi sang lô thứ hai. */
    private static final int BATCH_SIZE = 10;

    private MessageRepository messageRepo;
    private MessagePurgeService purgeService;
    private StorageClient storage;
    private AttachmentRepository attachmentRepo;
    private AttachmentReferenceCleaner attachmentCleaner;
    private MessageGcJob gcJob;
    private final String publicBaseUrl = "http://localhost:9000/chat-attachments";

    @BeforeEach
    void setUp() {
        messageRepo = mock(MessageRepository.class);
        purgeService = mock(MessagePurgeService.class);
        storage = mock(StorageClient.class);
        attachmentRepo = mock(AttachmentRepository.class);
        // Feature 031 — Quy tắc "chỉ xoá object khi hết tham chiếu" đã tách sang
        // AttachmentReferenceCleaner để kho cá nhân dùng chung. Dựng collaborator
        // THẬT (không mock) để bộ test này tiếp tục khoá đúng hành vi cũ.
        attachmentCleaner = new AttachmentReferenceCleaner(attachmentRepo, storage, publicBaseUrl);
        gcJob = new MessageGcJob(messageRepo, purgeService, attachmentCleaner, Duration.ofDays(30), BATCH_SIZE);
    }

    @Test
    @DisplayName("Không có tin nhắn soft-deleted quá hạn -> không xóa gì cả")
    void noExpiredMessages_doesNothing() {
        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(Collections.emptyList());

        gcJob.cleanup();

        verify(purgeService, never()).purge(anyString(), any());
        verify(storage, never()).delete(anyString());
    }

    @Test
    @DisplayName("Có tin nhắn soft-deleted quá hạn không kèm file -> chỉ xóa trong DB")
    void expiredMessageWithoutAttachment_deletesOnlyFromDb() {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_1");
        when(msg.getAttachmentUrl()).thenReturn(null);

        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));

        gcJob.cleanup();

        verify(storage, never()).delete(anyString());
        verify(purgeService, times(1)).purge("m_1", null);
    }

    @Test
    @DisplayName("Có tin nhắn soft-deleted quá hạn kèm file hợp lệ -> xóa file và xóa trong DB")
    void expiredMessageWithValidAttachment_deletesFileAndDb() {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_1");
        when(msg.getAttachmentUrl()).thenReturn(publicBaseUrl + "/img/2026/06/file.png");

        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));

        gcJob.cleanup();

        verify(storage, times(1)).delete("img/2026/06/file.png");
        verify(purgeService, times(1)).purge("m_1", null);
    }

    @Test
    @DisplayName("Có tin nhắn kèm file không khớp base URL -> không xóa file, chỉ xóa DB")
    void expiredMessageWithInvalidAttachmentUrl_deletesOnlyDb() {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_1");
        // Khác domain/prefix
        when(msg.getAttachmentUrl()).thenReturn("http://other-domain.com/files/img.png");

        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));

        gcJob.cleanup();

        verify(storage, never()).delete(anyString());
        verify(purgeService, times(1)).purge("m_1", null);
    }

    @Test
    @DisplayName("Xóa storage lỗi trên 1 tin nhắn -> vẫn tiếp tục xóa các tin nhắn khác")
    void storageDeleteThrowsException_continuesProcessingOtherMessages() {
        MessageEntity msg1 = mock(MessageEntity.class);
        when(msg1.getId()).thenReturn("m_1");
        when(msg1.getAttachmentUrl()).thenReturn(publicBaseUrl + "/img/file1.png");

        MessageEntity msg2 = mock(MessageEntity.class);
        when(msg2.getId()).thenReturn("m_2");
        when(msg2.getAttachmentUrl()).thenReturn(publicBaseUrl + "/img/file2.png");

        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg1, msg2));

        // msg1 xóa storage bị lỗi
        doThrow(new RuntimeException("MinIO error")).when(storage).delete("img/file1.png");

        gcJob.cleanup();

        // Vẫn gọi delete cho msg2
        verify(storage, times(1)).delete("img/file2.png");
        // Vẫn purge msg2 trong DB
        verify(purgeService, times(1)).purge("m_2", null);
        // msg1 không bị purge vì bị ngắt bởi exception trước khi gọi DB delete
        verify(purgeService, never()).purge(eq("m_1"), any());
    }

    @Test
    @DisplayName("Nhiều tin hơn một lô → nạp lô kế tiếp bắt đầu SAU tin cuối của lô trước, tới khi hết")
    void moreMessagesThanOneBatch_pagesByCursorUntilExhausted() {
        // given — lô 2 tin: lô 1 đầy, lô 2 còn 1 tin
        var twoPerBatchJob = new MessageGcJob(messageRepo, purgeService, attachmentCleaner, Duration.ofDays(30), 2);
        Instant t0 = Instant.parse("2026-01-01T00:00:00Z");
        var first = expiredMessage("m_1", t0);
        var second = expiredMessage("m_2", t0.plusSeconds(1));
        var third = expiredMessage("m_3", t0.plusSeconds(2));
        when(messageRepo.findGcCandidatesOlderThan(any(), eq(Instant.EPOCH), eq(""), any()))
                .thenReturn(List.of(first, second));
        when(messageRepo.findGcCandidatesOlderThan(any(), eq(t0.plusSeconds(1)), eq("m_2"), any()))
                .thenReturn(List.of(third));

        // when
        twoPerBatchJob.cleanup();

        // then
        verify(purgeService).purge("m_1", t0);
        verify(purgeService).purge("m_2", t0.plusSeconds(1));
        verify(purgeService).purge("m_3", t0.plusSeconds(2));
        verify(messageRepo, times(2)).findGcCandidatesOlderThan(any(), any(), any(), any());
    }

    private static MessageEntity expiredMessage(String id, Instant createdAt) {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn(id);
        when(msg.getCreatedAt()).thenReturn(createdAt);
        return msg;
    }

    // --- Feature 016 (FR-010) — attachment dùng chung giữa nhiều tin (forward) ---

    @Test
    @DisplayName("Purge tin có attachment còn tin khác tham chiếu (forward) -> GIỮ object, chỉ xóa DB")
    void purgeMessage_attachmentStillReferenced_keepsObject() {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_src");
        when(msg.getAttachmentId()).thenReturn("att_shared");
        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));
        // Còn 1 tin forward khác trỏ cùng attachment.
        when(attachmentRepo.countMessagesReferencingExcluding("att_shared", "m_src"))
                .thenReturn(1L);

        gcJob.cleanup();

        verify(storage, never()).delete(anyString());
        verify(attachmentRepo, never()).save(any());
        verify(purgeService, times(1)).purge("m_src", null);
    }

    @Test
    @DisplayName("Purge tin CUỐI CÙNG tham chiếu attachment -> xóa object + đánh dấu row DELETED")
    void purgeLastReferencingMessage_deletesObjectAndMarksRow() {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_last");
        when(msg.getAttachmentId()).thenReturn("att_1");
        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));
        when(attachmentRepo.countMessagesReferencingExcluding("att_1", "m_last"))
                .thenReturn(0L);
        var attachment = new AttachmentEntity("att_1", "u_a", "img/2026/07/x.png",
                "image/png", 10L, "x.png", null, null, null, true, Instant.now());
        attachment.setStatus(AttachmentEntity.Status.ATTACHED);
        when(attachmentRepo.findById("att_1")).thenReturn(Optional.of(attachment));

        gcJob.cleanup();

        verify(storage, times(1)).delete("img/2026/07/x.png");
        assertThat(attachment.getStatus()).isEqualTo(AttachmentEntity.Status.DELETED);
        verify(attachmentRepo, times(1)).save(attachment);
        verify(purgeService, times(1)).purge("m_last", null);
    }

    @Test
    // Quyết định 2026-09-27: giữ dòng "Tin nhắn đã được thu hồi" trong lịch sử như Zalo
    @DisplayName("Tin THU HỒI quá hạn kèm file → xoá object, bỏ tham chiếu tệp, KHÔNG xoá cứng dòng tin")
    void expiredRecalledMessage_deletesObjectButKeepsRow() {
        // given
        Instant createdAt = Instant.now().minus(Duration.ofDays(40));
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_recalled");
        when(msg.getCreatedAt()).thenReturn(createdAt);
        when(msg.isRecalled()).thenReturn(true);
        when(msg.getAttachmentId()).thenReturn("att_r");
        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));
        when(attachmentRepo.countMessagesReferencingExcluding("att_r", "m_recalled")).thenReturn(0L);
        var attachment = new AttachmentEntity("att_r", "u_a", "file/2026/08/r.pdf",
                "application/pdf", 10L, "r.pdf", null, null, null, true, Instant.now());
        attachment.setStatus(AttachmentEntity.Status.ATTACHED);
        when(attachmentRepo.findById("att_r")).thenReturn(Optional.of(attachment));

        // when
        gcJob.cleanup();

        // then
        verify(storage, times(1)).delete("file/2026/08/r.pdf");
        verify(messageRepo, times(1)).forgetStorageReferenceOfRecalled("m_recalled", createdAt);
        verify(purgeService, never()).purge(anyString(), any());
    }

    @Test
    @DisplayName("Tin vừa thu hồi vừa bị xoá mềm (nhóm giải tán) → xoá cứng như tin xoá mềm")
    void expiredRecalledAndDeletedMessage_isPurged() {
        MessageEntity msg = mock(MessageEntity.class);
        when(msg.getId()).thenReturn("m_both");
        when(msg.isRecalled()).thenReturn(true);
        when(msg.getDeletedAt()).thenReturn(Instant.now().minus(Duration.ofDays(35)));
        when(messageRepo.findGcCandidatesOlderThan(any(), any(), any(), any())).thenReturn(List.of(msg));

        gcJob.cleanup();

        verify(purgeService, times(1)).purge("m_both", null);
        verify(messageRepo, never()).forgetStorageReferenceOfRecalled(anyString(), any());
    }
}
