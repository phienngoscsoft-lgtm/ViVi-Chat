package com.example.chat.chat.sticker;

import com.example.chat.common.ApiException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Feature 011 — Service catalog sticker + validate khi gửi sticker.
 *
 * <p>Chỉ trả pack/sticker thuộc pack <strong>active=true</strong> qua catalog
 * (FR-021). Khi send sticker, {@link #findStickerForSend(String)} verify
 * sticker tồn tại VÀ thuộc pack active — pack bị disable sau seed sẽ
 * không gửi được nữa. Tin cũ render qua URL trực tiếp không bị impacted.
 */
@Service
public class StickerService {

    private final StickerPackRepository packRepo;
    private final StickerRepository stickerRepo;

    public StickerService(StickerPackRepository packRepo, StickerRepository stickerRepo) {
        this.packRepo = packRepo;
        this.stickerRepo = stickerRepo;
    }

    public StickerDtos.PackListResponse listActivePacks() {
        var packs = packRepo.findByActiveTrueOrderBySortOrderAsc();
        if (packs.isEmpty()) {
            return new StickerDtos.PackListResponse(List.of());
        }
        // Bulk count để tránh N+1.
        Map<String, Long> countByPack = new HashMap<>();
        for (var p : packs) {
            countByPack.put(p.getId(), stickerRepo.countByPackId(p.getId()));
        }
        var items = packs.stream()
                .map(p -> new StickerDtos.StickerPackSummary(
                        p.getId(), p.getSlug(), p.getName(), p.getCoverUrl(),
                        countByPack.getOrDefault(p.getId(), 0L).intValue(),
                        p.getSortOrder(), p.getVersion()))
                .toList();
        return new StickerDtos.PackListResponse(items);
    }

    public StickerDtos.PackDetailResponse getPackDetail(String idOrSlug) {
        var pack = packRepo.findByIdAndActiveTrue(idOrSlug)
                .or(() -> packRepo.findBySlugAndActiveTrue(idOrSlug))
                .orElseThrow(() -> ApiException.notFound("Sticker pack not found"));
        var stickers = stickerRepo.findByPackIdOrderBySortOrderAsc(pack.getId())
                .stream()
                .map(StickerService::toRef)
                .toList();
        var summary = new StickerDtos.StickerPackSummary(
                pack.getId(), pack.getSlug(), pack.getName(), pack.getCoverUrl(),
                stickers.size(), pack.getSortOrder(), pack.getVersion());
        return new StickerDtos.PackDetailResponse(summary, stickers);
    }

    /**
     * Validate sticker khi user send tin. Chỉ chấp nhận sticker thuộc pack
     * active — pack disable thì gửi mới bị reject; tin cũ vẫn còn.
     *
     * <p>Feature 039 — Sticker cá nhân chỉ chủ được gửi như tin mới, và chỉ khi còn
     * trong bộ sưu tập (FR-030). Đây là chỗ chặn duy nhất cho mọi lối gửi mới (1:1,
     * nhóm, hàng đợi gửi lại) vì tất cả đều qua {@code MessageService.persist}; chuyển
     * tiếp chép sticker_id của tin có sẵn nên không đi qua đây — đúng ý đồ.
     *
     * <p>Phải gọi trong transaction của tin đang gửi: dấu "đã từng gửi" commit cùng tin.
     *
     * @throws ApiException 400 INVALID_STICKER nếu không tìm thấy hoặc pack inactive;
     *                      403 PERSONAL_STICKER_NOT_OWNED; 400 STICKER_DELETED
     */
    public StickerEntity findStickerForSend(String stickerId, String senderId) {
        var sticker = stickerRepo.findById(stickerId)
                .orElseThrow(() -> ApiException.badRequest(
                        "INVALID_STICKER", "Sticker không tồn tại"));
        if (sticker.isPersonal()) {
            markPersonalStickerSent(sticker, senderId);
            return sticker;
        }
        boolean packActive = packRepo.findByIdAndActiveTrue(sticker.getPackId()).isPresent();
        if (!packActive) {
            throw ApiException.badRequest(
                    "INVALID_STICKER", "Pack chứa sticker này đã bị tắt");
        }
        return sticker;
    }

    /**
     * Đánh dấu "đã từng gửi" bằng một UPDATE có điều kiện thay vì đọc rồi ghi: lệnh này
     * giữ khoá dòng tới khi tin commit, nên lượt xoá chạy song song
     * ({@code DELETE … WHERE first_sent_at IS NULL}) phải chờ rồi thấy cờ mới — sticker
     * vừa gửi không bao giờ bị xoá hẳn, tin không trỏ vào sticker đã mất.
     */
    private void markPersonalStickerSent(StickerEntity sticker, String senderId) {
        if (!sticker.getOwnerUserId().equals(senderId)) {
            throw new ApiException(HttpStatus.FORBIDDEN, "PERSONAL_STICKER_NOT_OWNED",
                    "Không thể gửi sticker cá nhân của người khác");
        }
        if (stickerRepo.markPersonalSent(sticker.getId(), senderId) == 0) {
            throw ApiException.badRequest("STICKER_DELETED",
                    "Sticker này đã bị xoá khỏi bộ sưu tập");
        }
    }

    /**
     * Build {@link StickerDtos.StickerRef} từ id để serialize lúc đọc lịch
     * sử. Trả null nếu sticker đã bị hard-delete (FE render fallback FR-015).
     */
    public StickerDtos.StickerRef refOrNullById(String stickerId) {
        if (stickerId == null) return null;
        return stickerRepo.findById(stickerId).map(StickerService::toRef).orElse(null);
    }

    /** Dạng gửi cho client của một sticker — dùng chung cho danh mục, tin nhắn và "Của tôi". */
    public static StickerDtos.StickerRef toRef(StickerEntity s) {
        return new StickerDtos.StickerRef(
                s.getId(), s.getUrl(), s.getMime(), s.getWidth(), s.getHeight(), s.isPersonal());
    }
}
