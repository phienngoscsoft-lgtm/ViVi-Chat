package com.example.chat.chat.forward;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

import java.time.Duration;
import java.time.Instant;

/**
 * Dọn bảng {@code message_forward_batches}. Mỗi lượt chuyển tiếp để lại một dòng kèm
 * cả response JSON, chỉ để client gửi lại cùng {@code clientBatchId} (mất mạng, bấm lại)
 * nhận đúng kết quả lần đầu — việc thử lại đó diễn ra trong vài phút chứ không phải mãi
 * mãi. Không có job này thì bảng phình theo mọi lượt chuyển tiếp từng có (rà soát DB
 * 2026-09-26). Giữ 1 ngày chứ không lâu hơn: response chép nội dung các tin vừa chuyển
 * tiếp, kể cả tin về sau bị thu hồi. Không bảng nào tham chiếu tới dòng ở đây, nên xoá
 * không để lại gì treo.
 */
@Component
public class ForwardBatchGcJob {

    private static final Logger log = LoggerFactory.getLogger(ForwardBatchGcJob.class);

    private final MessageForwardBatchRepository batchRepo;
    private final Duration gracePeriod;

    public ForwardBatchGcJob(
            MessageForwardBatchRepository batchRepo,
            @Value("${app.forward.batch-gc.grace-period:PT24H}") Duration gracePeriod) {
        this.batchRepo = batchRepo;
        this.gracePeriod = gracePeriod;
    }

    @Scheduled(cron = "${app.forward.batch-gc.cron:0 45 3 * * *}")
    public void cleanup() {
        try {
            Instant before = Instant.now().minus(gracePeriod);
            int deleted = batchRepo.deleteCreatedBefore(before);
            if (deleted > 0) {
                log.info("GC message_forward_batches: đã xoá {} snapshot chuyển tiếp cũ hơn {}", deleted, before);
            }
        } catch (Exception e) {
            log.error("Lỗi khi GC message_forward_batches: {}", e.getMessage(), e);
        }
    }
}
