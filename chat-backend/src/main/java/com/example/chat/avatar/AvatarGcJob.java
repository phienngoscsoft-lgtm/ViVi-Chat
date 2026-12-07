package com.example.chat.avatar;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.List;

/**
 * Feature 015 — Job quét và dọn dẹp các tệp avatar rác cũ trong storage và DB.
 *
 * <p>Mục đích trì hoãn việc xóa: Cho phép client tiếp tục đọc ảnh từ cache của trình duyệt/CDN
 * trước khi ảnh cũ thực sự bị hủy vật lý. Sau thời gian grace period, tệp tin sẽ bị dọn dẹp.
 */
@Component
public class AvatarGcJob {

    private static final Logger log = LoggerFactory.getLogger(AvatarGcJob.class);

    private final AvatarTrashRepository trashRepo;
    private final AvatarStorage storage;
    private final AvatarProperties props;

    public AvatarGcJob(AvatarTrashRepository trashRepo, AvatarStorage storage, AvatarProperties props) {
        this.trashRepo = trashRepo;
        this.storage = storage;
        this.props = props;
    }

    /**
     * Chạy định kỳ để dọn dẹp avatar đã bị đưa vào trash lâu hơn thời gian grace period.
     */
    @Scheduled(cron = "${app.avatar.gc.cron}")
    @Transactional
    public void cleanup() {
        var gracePeriod = props.gc().gracePeriod();
        var before = Instant.now().minus(gracePeriod);
        List<AvatarTrashEntity> trashList = trashRepo.findOlderThan(before);

        if (trashList.isEmpty()) {
            return;
        }

        log.info("Bắt đầu GC dọn dẹp avatar rác: tìm thấy {} bản ghi cần dọn", trashList.size());

        for (AvatarTrashEntity entity : trashList) {
            String scope = entity.getScope();
            String baseKey = entity.getBaseKey();
            String mime = entity.getMime();

            // Xóa mọi cỡ ảnh của phiên bản này
            try {
                for (String objectKey : objectKeysOf(scope, baseKey, mime)) {
                    storage.delete(objectKey);
                }
                trashRepo.delete(entity);
                log.info("Đã xóa vật lý và DB record cho avatar trash id={}, baseKey={}", entity.getId(), baseKey);
            } catch (Exception e) {
                log.error("Không thể dọn dẹp avatar trash id={}, baseKey={}: {}", entity.getId(), baseKey, e.getMessage(), e);
            }
        }
    }

    /** Ảnh bìa có bộ cỡ riêng; avatar user và avatar nhóm dùng chung 4 cỡ vuông. */
    private static List<String> objectKeysOf(String scope, String baseKey, String mime) {
        if (AvatarTrashEntity.SCOPE_COVER.equals(scope)) {
            return CoverSizes.ALL.stream()
                    .map(size -> CoverDto.objectKeyOf(baseKey, mime, size))
                    .toList();
        }
        String ext = AvatarDto.extOf(mime);
        return AvatarSizes.ALL.stream()
                .map(size -> scope + "/" + baseKey + "/" + size.fileNamePart() + "." + ext)
                .toList();
    }
}
