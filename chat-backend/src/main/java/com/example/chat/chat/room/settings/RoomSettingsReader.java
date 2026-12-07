package com.example.chat.chat.room.settings;

import org.springframework.stereotype.Component;

/**
 * Feature 029 — Đường đọc cấu hình nhóm, khoan dung với hàng thiếu.
 *
 * <p><b>Thiếu hàng nghĩa là "dùng mặc định", không phải lỗi</b> (research.md
 * QĐ-B). Backfill và bước chèn lúc tạo nhóm đều là đường có thể lỡ; nếu thiếu
 * hàng mà ném lỗi thì một sơ suất vận hành biến thành nhóm không dùng được.
 *
 * <p>Tách khỏi {@link RoomSettingsService} vì {@code RoomAccessGuard} cần đọc cấu
 * hình, còn service ghi cần chính guard đó để kiểm quyền — để chung một lớp là
 * vòng phụ thuộc constructor.
 */
@Component
public class RoomSettingsReader {

    private final RoomSettingsRepository repository;

    public RoomSettingsReader(RoomSettingsRepository repository) {
        this.repository = repository;
    }

    /**
     * Cấu hình hiện tại của nhóm. Khi chưa có hàng, trả về một entity mang toàn
     * bộ mặc định — <b>không</b> lưu xuống CSDL, vì đường đọc không được có tác
     * dụng phụ ghi.
     */
    public RoomSettingsEntity read(String conversationId) {
        return repository.findById(conversationId)
                .orElseGet(() -> new RoomSettingsEntity(conversationId));
    }
}
