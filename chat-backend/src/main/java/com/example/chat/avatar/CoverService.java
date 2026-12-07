package com.example.chat.avatar;

import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import com.example.chat.user.UserEntity;
import com.example.chat.user.UserJpaRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.UUID;

/**
 * Đặt / gỡ ảnh bìa hồ sơ của chính người dùng.
 *
 * <p>Cùng trình tự an toàn với avatar ({@link AvatarService}): ghi ảnh mới lên storage
 * TRƯỚC, rồi mới đổi DB — storage lỗi thì ảnh bìa cũ vẫn dùng được. Phiên bản cũ vào
 * {@code avatar_trash} (scope {@code cover}) để {@link AvatarGcJob} xoá sau thời gian
 * chờ, tránh vỡ ảnh ở client còn giữ URL cũ.
 *
 * <p>Không phát realtime: người khác chỉ thấy ảnh bìa khi mở popup hồ sơ, và popup
 * luôn tải lại hồ sơ mỗi lần mở.
 */
@Service
public class CoverService {

    private static final Logger log = LoggerFactory.getLogger(CoverService.class);

    private final CoverImageProcessor processor;
    private final AvatarStorage storage;
    private final AvatarTrashRepository trashRepo;
    private final UserJpaRepository userJpa;
    private final AvatarProperties props;

    public CoverService(CoverImageProcessor processor,
                        AvatarStorage storage,
                        AvatarTrashRepository trashRepo,
                        UserJpaRepository userJpa,
                        AvatarProperties props) {
        this.processor = processor;
        this.storage = storage;
        this.trashRepo = trashRepo;
        this.userJpa = userJpa;
        this.props = props;
    }

    @Transactional
    public CoverDto uploadMyCover(String userId, byte[] fileBytes, String contentType) {
        if (fileBytes == null || fileBytes.length == 0) {
            throw new InvalidAvatarImageException("File trống");
        }
        var user = findUser(userId);
        var bySize = processor.process(fileBytes, contentType);
        var newBaseKey = UUID.randomUUID().toString();
        var mime = CoverImageProcessor.OUTPUT_MIME;

        for (var entry : bySize.entrySet()) {
            storage.put(CoverDto.objectKeyOf(newBaseKey, mime, entry.getKey()), entry.getValue(), mime);
        }
        trashCurrentCover(user);

        user.setCoverBaseKey(newBaseKey);
        user.setCoverMime(mime);
        user.setUpdatedAt(Instant.now());
        userJpa.save(user);

        log.info("User cover updated userId={} baseKey={}", userId, newBaseKey);
        return CoverDto.ofNullable(newBaseKey, mime, props.publicBaseUrl());
    }

    /** Idempotent — chưa có ảnh bìa thì không làm gì. */
    @Transactional
    public void deleteMyCover(String userId) {
        var user = findUser(userId);
        if (user.getCoverBaseKey() == null) {
            return;
        }
        trashCurrentCover(user);
        user.setCoverBaseKey(null);
        user.setCoverMime(null);
        user.setUpdatedAt(Instant.now());
        userJpa.save(user);
        log.info("User cover deleted userId={}", userId);
    }

    private UserEntity findUser(String userId) {
        return userJpa.findById(userId)
                .orElseThrow(() -> ApiException.notFound("User not found"));
    }

    private void trashCurrentCover(UserEntity user) {
        if (user.getCoverBaseKey() == null || user.getCoverMime() == null) {
            return;
        }
        var id = "at_" + UlidCreator.nextUlid();
        trashRepo.save(new AvatarTrashEntity(id, AvatarTrashEntity.SCOPE_COVER,
                user.getCoverBaseKey(), user.getCoverMime(), Instant.now()));
    }
}
