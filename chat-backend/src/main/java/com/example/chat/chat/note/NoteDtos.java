package com.example.chat.chat.note;

import com.example.chat.avatar.AvatarDto;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public final class NoteDtos {
    private NoteDtos() {}

    /**
     * Tạo ghi chú. Resolve hội thoại theo {@code conversationId} (nhóm) hoặc
     * {@code peerId} (tin nhắn riêng) — cùng khuôn với tạo bình chọn.
     */
    public record CreateNoteRequest(
            String conversationId,
            String peerId,

            @NotBlank
            @Size(max = 2000)
            String content,

            /** Ghim ngay lúc tạo. Null = không ghim. */
            Boolean pinned
    ) {}

    /** Sửa nội dung ghi chú. Chỉ tác giả gọi được. */
    public record UpdateNoteRequest(
            @NotBlank
            @Size(max = 2000)
            String content
    ) {}

    /** Ghim / bỏ ghim ghi chú lên đầu bảng tin. Tác giả hoặc quản trị viên. */
    public record PinNoteRequest(boolean pinned) {}

    /**
     * Ghi chú trả về cho client. Kèm {@code creatorDisplayName} để bảng tin khỏi
     * phải tra thêm một vòng cho từng ghi chú.
     */
    public record NoteView(
            String id,
            String conversationId,
            String creatorId,
            String creatorDisplayName,
            /** Avatar tác giả — null khi chưa đặt avatar hoặc tài khoản đã bị xoá. */
            AvatarDto creatorAvatar,
            String content,
            long createdAt,
            long updatedAt,
            boolean edited,
            boolean pinned
    ) {}
}
