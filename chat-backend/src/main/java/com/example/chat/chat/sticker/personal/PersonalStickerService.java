package com.example.chat.chat.sticker.personal;

import com.example.chat.chat.attachment.StorageClient;
import com.example.chat.chat.message.MessageContentType;
import com.example.chat.chat.message.MessageEntity;
import com.example.chat.chat.sticker.StickerEntity;
import com.example.chat.chat.sticker.StickerRepository;
import com.example.chat.chat.sticker.StickerService;
import com.example.chat.common.ApiException;
import com.example.chat.common.UlidCreator;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

import java.time.Instant;
import java.time.LocalDate;
import java.util.function.Supplier;

/**
 * Feature 039 — Bộ sưu tập "Sticker của tôi": tạo, lưu từ tin, xoá, liệt kê.
 *
 * <p>Ba bất biến mà mọi lối ghi phải giữ:
 * <ul>
 *   <li><b>Trần 100 sticker / 30 lượt mỗi ngày</b> (FR-019/020) — kiểm lại DƯỚI khoá người
 *       dùng, nên nhiều máy gửi cùng lúc cũng không vượt (FR-021).</li>
 *   <li><b>Tin đã gửi luôn hiện được</b> (FR-034) — sticker từng gửi chỉ bị ẩn, không bao
 *       giờ bị xoá dòng; quyết định ẩn hay xoá dựa trên {@code first_sent_at} đặt lúc gửi,
 *       không quét bảng messages (sticker_id nằm trong JSONB, không index).</li>
 *   <li><b>Không mất object đang dùng</b> — thêm/xoá ảnh cùng hash xếp hàng dưới khoá ảnh;
 *       file chỉ bị xoá khi không còn sticker nào (của bất kỳ ai) trỏ tới (FR-035/036).</li>
 * </ul>
 *
 * <p>Xử lý ảnh (tốn bộ nhớ) chạy NGOÀI transaction, qua {@link StickerProcessingGate}; chỉ
 * phần ghi DB + kho nằm trong transaction để khoá không bị giữ trong lúc giải mã ảnh.
 */
@Service
public class PersonalStickerService {

    /**
     * Prefix đã được seed-stickers.sh mở public-read (đường dẫn ảnh dùng được ngay, cache
     * lâu dài — FR-038) và nằm trong bucket chat-attachments mà backup-prod.sh sao lưu
     * hằng đêm (FR-039). Chuyển sang bucket khác là backup bỏ sót mà không báo lỗi.
     */
    static final String OBJECT_KEY_PREFIX = "sticker/personal/";

    private static final String STICKER_ID_PREFIX = "ps_";

    private final StickerRepository stickerRepo;
    private final StickerImageRepository imageRepo;
    private final PersonalStickerDailyUsageRepository usageRepo;
    private final PersonalStickerLocks locks;
    private final StickerImageProcessor processor;
    private final StickerProcessingGate gate;
    private final StorageClient storage;
    private final PersonalStickerProperties props;
    private final TransactionTemplate tx;
    private final SourceMessageAccess sourceMessageAccess;

    public PersonalStickerService(StickerRepository stickerRepo,
                                  StickerImageRepository imageRepo,
                                  PersonalStickerDailyUsageRepository usageRepo,
                                  PersonalStickerLocks locks,
                                  StickerImageProcessor processor,
                                  StickerProcessingGate gate,
                                  StorageClient storage,
                                  PersonalStickerProperties props,
                                  PlatformTransactionManager transactionManager,
                                  SourceMessageAccess sourceMessageAccess) {
        this.stickerRepo = stickerRepo;
        this.imageRepo = imageRepo;
        this.usageRepo = usageRepo;
        this.locks = locks;
        this.processor = processor;
        this.gate = gate;
        this.storage = storage;
        this.props = props;
        this.tx = new TransactionTemplate(transactionManager);
        this.sourceMessageAccess = sourceMessageAccess;
    }

    @Transactional(readOnly = true)
    public PersonalStickerDtos.ListResponse listMine(String userId) {
        var items = stickerRepo.findActivePersonal(userId).stream()
                .map(StickerService::toRef)
                .toList();
        return new PersonalStickerDtos.ListResponse(items, quotaOf(userId));
    }

    /** Tạo sticker từ ảnh ứng dụng gửi lên (ảnh trong máy hoặc ảnh lấy từ tin nhắn). */
    public PersonalStickerDtos.SaveResponse createFromUpload(String userId, byte[] uploaded) {
        // Báo hết chỗ trước khi tốn CPU/bộ nhớ xử lý ảnh; kiểm lại dưới khoá ở dưới.
        rejectIfNoRoom(userId);
        ProcessedStickerImage processed = gate.runExclusive(() -> processor.process(uploaded));
        return tx.execute(status -> addToCollection(
                userId, processed.sha256Hex(), () -> storeImageIfAbsent(processed)));
    }

    /** "Lưu thành sticker" từ một tin sticker cá nhân — dùng chung ảnh, không xử lý lại. */
    public PersonalStickerDtos.SaveResponse saveFromMessage(String userId, String messageId) {
        String imageHash = personalStickerImageOf(sourceMessageAccess.requireViewable(userId, messageId));
        return tx.execute(status -> addToCollection(userId, imageHash, () -> existingImage(imageHash)));
    }

    /**
     * Xoá khỏi "Của tôi". Đã từng gửi → chỉ ẩn; chưa từng gửi → xoá hẳn, kèm file nếu
     * không còn ai dùng. Gọi lại với sticker đã ẩn là no-op (idempotent).
     */
    public void deleteFromCollection(String userId, String stickerId) {
        tx.executeWithoutResult(status -> {
            locks.lockUser(userId);
            StickerEntity sticker = stickerRepo.findById(stickerId)
                    .filter(found -> userId.equals(found.getOwnerUserId()))
                    .orElseThrow(() -> ApiException.notFound("Sticker không có trong bộ sưu tập của bạn"));
            if (sticker.isHidden()) {
                return;
            }
            if (stickerRepo.deleteUnsentPersonal(stickerId, userId) == 1) {
                removeImageIfUnused(sticker.getImageHash());
                return;
            }
            stickerRepo.hidePersonal(stickerId, userId);
        });
    }

    /**
     * Phần chung của tạo và lưu: dưới khoá người dùng, dùng lại sticker cùng ảnh nếu có
     * (đang có → trả về, không trừ lượt; đã ẩn → khôi phục), không thì thêm mới.
     */
    private PersonalStickerDtos.SaveResponse addToCollection(String userId, String imageHash,
                                                             Supplier<StickerImageEntity> imageSource) {
        locks.lockUser(userId);
        var existing = stickerRepo.findByOwnerUserIdAndImageHash(userId, imageHash);
        if (existing.isPresent() && !existing.get().isHidden()) {
            return new PersonalStickerDtos.SaveResponse(
                    StickerService.toRef(existing.get()), true, quotaOf(userId));
        }
        rejectIfNoRoom(userId);
        Instant now = Instant.now();
        StickerEntity sticker = existing
                .map(hidden -> {
                    hidden.restoreToCollection(now);
                    return hidden;
                })
                .orElseGet(() -> stickerRepo.save(StickerEntity.personal(
                        newStickerId(), userId, imageHash, imageSource.get().snapshot(), now)));
        usageRepo.incrementAndPruneOlder(userId, today());
        return new PersonalStickerDtos.SaveResponse(StickerService.toRef(sticker), false, quotaOf(userId));
    }

    /**
     * Lưu ảnh lên kho nếu chưa có ai dùng ảnh này. Tải lên TRONG transaction: kho lỗi thì
     * rollback, không để lại dòng trỏ vào object chưa có.
     */
    private StickerImageEntity storeImageIfAbsent(ProcessedStickerImage processed) {
        String hash = processed.sha256Hex();
        locks.lockImage(hash);
        return imageRepo.findById(hash).orElseGet(() -> {
            String objectKey = OBJECT_KEY_PREFIX + hash + "." + processed.fileExtension();
            String url = storage.upload(objectKey, processed.bytes(), processed.mime());
            return imageRepo.save(new StickerImageEntity(hash, objectKey, url, processed.mime(),
                    processed.width(), processed.height(), processed.bytes().length, Instant.now()));
        });
    }

    /**
     * Ảnh của sticker nguồn chắc chắn còn: sticker đã từng nằm trong tin thì không bao giờ
     * bị xoá hẳn, nên ảnh của nó luôn có người dùng.
     */
    private StickerImageEntity existingImage(String imageHash) {
        return imageRepo.findById(imageHash)
                .orElseThrow(() -> ApiException.notFound("Ảnh sticker không còn"));
    }

    /** Xoá object rồi xoá dòng TRƯỚC commit, dưới khoá ảnh — bên tạo cùng ảnh phải chờ. */
    private void removeImageIfUnused(String imageHash) {
        locks.lockImage(imageHash);
        if (imageRepo.isReferencedByAnySticker(imageHash)) {
            return;
        }
        imageRepo.findById(imageHash).ifPresent(image -> {
            storage.delete(image.getObjectKey());
            imageRepo.delete(image);
        });
    }

    private String personalStickerImageOf(MessageEntity message) {
        boolean isStickerMessage = MessageContentType.STICKER.equals(message.getContentType())
                && message.getStickerId() != null;
        if (!isStickerMessage) {
            throw notPersonalSticker();
        }
        return stickerRepo.findById(message.getStickerId())
                .filter(StickerEntity::isPersonal)
                .map(StickerEntity::getImageHash)
                .orElseThrow(PersonalStickerService::notPersonalSticker);
    }

    private static ApiException notPersonalSticker() {
        return ApiException.badRequest("NOT_PERSONAL_STICKER",
                "Chỉ lưu được sticker cá nhân thành sticker của bạn");
    }

    private void rejectIfNoRoom(String userId) {
        if (stickerRepo.countActivePersonal(userId) >= props.maxActivePerUser()) {
            throw new ApiException(HttpStatus.CONFLICT, "STICKER_COLLECTION_FULL",
                    "Bộ sưu tập đã đủ " + props.maxActivePerUser() + " sticker, hãy xoá bớt để thêm mới");
        }
        if (usageRepo.usedOn(userId, today()) >= props.dailyCreateLimit()) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "STICKER_DAILY_LIMIT",
                    "Bạn đã dùng hết " + props.dailyCreateLimit() + " lượt tạo sticker hôm nay");
        }
    }

    private PersonalStickerDtos.Quota quotaOf(String userId) {
        return new PersonalStickerDtos.Quota(
                props.maxActivePerUser(),
                (int) stickerRepo.countActivePersonal(userId),
                props.dailyCreateLimit(),
                usageRepo.usedOn(userId, today()));
    }

    private LocalDate today() {
        return LocalDate.now(props.quotaZoneId());
    }

    private static String newStickerId() {
        return STICKER_ID_PREFIX + UlidCreator.nextUlid();
    }
}
