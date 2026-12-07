package com.example.chat.chat.mydocuments;

import com.example.chat.config.AppProperties;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.time.Instant;

/**
 * Feature 031 — Quyết định một mục vào kho thuộc diện dài hạn hay lưu tạm.
 *
 * <p>Đọc trạng thái TRƯỚC lượt lưu: kho chưa vượt trần thì mục là dài hạn, kể cả
 * khi chính nó làm tràn. Hạn mức là hàng rào mềm — cho một lượt vượt trần rồi
 * cảnh báo "đã đầy" dễ hiểu hơn nhiều so với việc xếp một tệp vào diện lưu tạm
 * chỉ vì nó <i>sẽ</i> làm tràn (research R3).
 *
 * <p>Không khoá bảng: hai thiết bị lưu song song có thể cùng thấy "còn chỗ" và
 * cùng vào diện dài hạn. Kho vượt trần một chút, lượt sau tự vào lưu tạm — đánh
 * đổi có chủ ý để không đặt một điểm tranh chấp lên đường nóng.
 */
@Service
public class MyDocumentsStorageClassifier {

    /** Diện lưu trữ đã quyết cho một mục, kèm mốc hết hạn nếu là lưu tạm. */
    public record Classification(MyDocumentsItemEntity.StorageClass storageClass, Instant expiresAt) {

        static Classification permanent() {
            return new Classification(MyDocumentsItemEntity.StorageClass.PERMANENT, null);
        }

        static Classification temporary(Instant expiresAt) {
            return new Classification(MyDocumentsItemEntity.StorageClass.TEMPORARY, expiresAt);
        }
    }

    private final MyDocumentsStorageService storageService;
    private final Duration temporaryTtl;
    private final long quotaBytes;

    public MyDocumentsStorageClassifier(MyDocumentsStorageService storageService,
                                        AppProperties props) {
        this.storageService = storageService;
        this.temporaryTtl = Duration.ofDays(props.myDocuments().temporaryTtlDays());
        this.quotaBytes = props.myDocuments().quotaBytes();
    }

    public Classification classify(String ownerId, Instant now) {
        if (storageService.usedBytes(ownerId) < quotaBytes) {
            return Classification.permanent();
        }
        return Classification.temporary(now.plus(temporaryTtl));
    }
}
