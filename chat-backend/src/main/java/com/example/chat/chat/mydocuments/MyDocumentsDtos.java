package com.example.chat.chat.mydocuments;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.Size;

import java.util.List;

/** Feature 030 — DTO của kho cá nhân "My Documents". */
public final class MyDocumentsDtos {
    private MyDocumentsDtos() {}

    /** Kho của người gọi. `type` luôn là "self" — trả ra để client khỏi đoán. */
    public record StoreResponse(String conversationId, String type, long createdAt) {}

    /**
     * Lưu tin nhắn từ hội thoại khác vào kho.
     *
     * <p>{@code clientBatchId} do client sinh, giữ idempotency khi retry mạng:
     * gửi lại cùng giá trị trả về kết quả cũ thay vì tạo bản sao thứ hai. Người
     * dùng chủ ý lưu lại cùng một tin thì client sinh id mới (FR-008).
     */
    public record SaveRequest(
            @NotEmpty
            List<@Size(max = 40) String> messageIds,
            @NotBlank @Size(max = 64) String clientBatchId
    ) {}

    public record SaveResponse(String batchId, List<SavedItem> created) {}

    public record SavedItem(String messageId, String conversationId,
                            String forwardedFromMessageId) {}

    // --- Feature 031 — dung lượng, lưu tạm và dọn dẹp ---

    /**
     * Trạng thái dung lượng của kho.
     *
     * <p>{@code state} do server suy sẵn để bốn nền tảng client không phải lặp
     * lại phép so ngưỡng — đổi ngưỡng bằng env là mọi nơi đổi theo (FR-008).
     */
    public record StorageUsageResponse(
            long usedBytes,
            long quotaBytes,
            int warnPercent,
            String state,
            List<StorageBreakdownEntry> breakdown,
            TemporarySummary temporary
    ) {}

    public record StorageBreakdownEntry(String kind, long bytes, int count) {}

    /** Lưu tạm không tính vào {@code usedBytes} (FR-003) nhưng cần cho cảnh báo sắp mất. */
    public record TemporarySummary(int count, long bytes, Long nextExpiryAt) {}

    public record CleanupItemPage(List<CleanupItem> items, String nextCursor) {}

    public record CleanupItem(
            String messageId,
            String kind,
            String name,
            long sizeBytes,
            String storageClass,
            Long expiresAt,
            long createdAt,
            String thumbnailUrl,
            String sourceMessageId,
            String sourceConversationId
    ) {}

    public record DeleteItemsRequest(
            @NotEmpty
            @Size(max = 100)
            List<@Size(max = 40) String> messageIds
    ) {}

    public record DeleteItemsResponse(int deletedCount, long freedBytes, long usedBytes) {}

    public record KeepItemResponse(String messageId, String storageClass, long usedBytes) {}

    /**
     * Sự kiện realtime khi mục rời khỏi kho — do người dùng xoá hoặc do hết hạn.
     * {@code usedBytes} đi kèm để client cập nhật thanh dung lượng mà không phải
     * gọi lại API (FR-025, FR-026).
     */
    public record ItemsRemovedEvent(String type, List<String> messageIds,
                                    String reason, long usedBytes, long at) {
        public static final String REASON_MANUAL = "manual";
        public static final String REASON_EXPIRED = "expired";

        public static ItemsRemovedEvent of(List<String> messageIds, String reason,
                                           long usedBytes, long at) {
            return new ItemsRemovedEvent("documents.items_removed", messageIds, reason, usedBytes, at);
        }
    }

    /** Sự kiện realtime khi một mục lưu tạm được giữ dài hạn (FR-013). */
    public record ItemKeptEvent(String type, String messageId, long usedBytes, long at) {
        public static ItemKeptEvent of(String messageId, long usedBytes, long at) {
            return new ItemKeptEvent("documents.item_kept", messageId, usedBytes, at);
        }
    }
}
