package com.example.chat.chat.attachment;

import com.example.chat.config.AppProperties;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

import org.springframework.transaction.PlatformTransactionManager;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

/**
 * Feature 016 (US4 — FR-009/FR-010/SC-005) — Unit test job dọn file mồ côi.
 */
class AttachmentGcJobTest {

    private AttachmentRepository attachmentRepo;
    private StorageClient storage;
    private AttachmentGcJob gcJob;

    @BeforeEach
    void setUp() {
        attachmentRepo = mock(AttachmentRepository.class);
        storage = mock(StorageClient.class);
        var props = new AppProperties(
                new AppProperties.Jwt("test-jwt-secret-32-bytes-long-enough-aaaaaaaa", 60, 30, 5),
                new AppProperties.Cors(List.of()),
                AppProperties.defaultMessageActions(),
                AppProperties.defaultTyping(),
                null,
                new AppProperties.ReadReceipts(50),
                AppProperties.defaultRoom(),
                new AppProperties.Attachment(24, "0 30 2 * * *"));
        gcJob = new AttachmentGcJob(attachmentRepo, storage, props, mock(PlatformTransactionManager.class));
    }

    /** Tệp PENDING quá hạn; lượt kiểm lại dưới khoá thấy đúng tệp này. */
    private AttachmentEntity pendingAttachment(String id) {
        var attachment = new AttachmentEntity(id, "u_a", "img/2026/07/" + id + ".png",
                "image/png", 10L, id + ".png", null, null, null, false,
                Instant.now().minusSeconds(3600 * 48));
        when(attachmentRepo.findForUpdateById(id)).thenReturn(Optional.of(attachment));
        return attachment;
    }

    @Test
    @DisplayName("PENDING quá hạn mồ côi (24h) → xóa object + đánh dấu DELETED")
    void shouldDeleteObjectAndMarkDeleted_whenPendingPastOrphanTtl() {
        var orphan = pendingAttachment("att_orphan");
        when(attachmentRepo.findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.PENDING), any(Instant.class)))
                .thenReturn(List.of(orphan));

        gcJob.cleanup();

        // Cutoff = now - 24h (theo config orphanHours).
        ArgumentCaptor<Instant> cutoff = ArgumentCaptor.forClass(Instant.class);
        verify(attachmentRepo).findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.PENDING), cutoff.capture());
        assertThat(cutoff.getValue())
                .as("cutoff phải xấp xỉ now - 24h")
                .isBetween(Instant.now().minusSeconds(24 * 3600 + 60),
                           Instant.now().minusSeconds(24 * 3600 - 60));

        verify(storage, times(1)).delete("img/2026/07/att_orphan.png");
        assertThat(orphan.getStatus()).isEqualTo(AttachmentEntity.Status.DELETED);
        verify(attachmentRepo).save(orphan);
    }

    @Test
    @DisplayName("Không có PENDING quá hạn → không xóa gì")
    void shouldDoNothing_whenNoOrphans() {
        when(attachmentRepo.findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.PENDING), any(Instant.class)))
                .thenReturn(List.of());

        gcJob.cleanup();

        verify(storage, never()).delete(anyString());
        verify(attachmentRepo, never()).save(any());
    }

    @Test
    @DisplayName("Xóa storage lỗi → giữ trạng thái PENDING để chu kỳ sau retry, vẫn dọn orphan khác")
    void shouldKeepPendingAndContinue_whenStorageDeleteFails() {
        var failing = pendingAttachment("att_fail");
        var ok = pendingAttachment("att_ok");
        when(attachmentRepo.findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.PENDING), any(Instant.class)))
                .thenReturn(List.of(failing, ok));
        doThrow(new RuntimeException("MinIO down"))
                .when(storage).delete("img/2026/07/att_fail.png");

        gcJob.cleanup();

        // att_fail giữ PENDING, không save (FR-009 retry an toàn).
        assertThat(failing.getStatus()).isEqualTo(AttachmentEntity.Status.PENDING);
        verify(attachmentRepo, never()).save(failing);
        // att_ok vẫn được dọn bình thường.
        assertThat(ok.getStatus()).isEqualTo(AttachmentEntity.Status.DELETED);
        verify(attachmentRepo).save(ok);
    }

    @Test
    // Rà soát DB 2026-09-26: danh sách PENDING đọc lúc đầu có thể đã cũ khi tới lượt xoá
    @DisplayName("Tệp vừa được gắn vào tin sau khi job lấy danh sách → kiểm lại dưới khoá thấy ATTACHED, không xoá object")
    void shouldSkip_whenAttachedBetweenScanAndRemoval() {
        // given — lúc quét còn PENDING, tới lượt xử lý thì đã ATTACHED
        var scanned = pendingAttachment("att_raced");
        var attachedMeanwhile = new AttachmentEntity("att_raced", "u_a", "img/2026/07/att_raced.png",
                "image/png", 10L, "att_raced.png", null, null, null, true,
                Instant.now().minusSeconds(3600 * 48));
        attachedMeanwhile.setStatus(AttachmentEntity.Status.ATTACHED);
        when(attachmentRepo.findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.PENDING), any(Instant.class)))
                .thenReturn(List.of(scanned));
        when(attachmentRepo.findForUpdateById("att_raced")).thenReturn(Optional.of(attachedMeanwhile));

        // when
        gcJob.cleanup();

        // then
        verify(storage, never()).delete(anyString());
        verify(attachmentRepo, never()).save(any());
        assertThat(attachedMeanwhile.getStatus()).isEqualTo(AttachmentEntity.Status.ATTACHED);
    }

    // FR-010 (Feature 030): file đã gắn tin dùng CHUNG giữa tin gốc và bản sao
    // trong My Documents. Job chỉ được quét PENDING — nếu ai đó nới sang ATTACHED
    // thì lưu vào kho xong, dọn rác chạy, và người dùng mất file đã cất.
    @Test
    @DisplayName("File đã gắn tin (ATTACHED) → không nằm trong diện dọn dù quá hạn")
    void shouldNeverScanAttached_whenCleaningOrphans() {
        when(attachmentRepo.findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.PENDING), any(Instant.class)))
                .thenReturn(List.of());

        gcJob.cleanup();

        verify(attachmentRepo, never()).findAllByStatusAndCreatedAtBefore(
                eq(AttachmentEntity.Status.ATTACHED), any(Instant.class));
        verify(storage, never()).delete(anyString());
    }

    // Feature 031 — Test "diện lưu trữ mặc định là PERMANENT" của đợt 1 đã bị gỡ
    // cùng hai cột trên attachments (V53): diện lưu trữ giờ thuộc mục trong kho,
    // không thuộc file. Hành vi tương ứng được khoá ở MyDocumentsItemWriterIT.
}
