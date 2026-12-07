package com.example.chat.chat.tag;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

import java.util.List;

/**
 * DTOs cho Feature 028 — quản lý thẻ phân loại hội thoại.
 */
public final class UserTagDtos {

    private UserTagDtos() {}

    /** Mã màu hex 6 chữ số, có dấu #. Frontend chọn từ bảng màu cố định. */
    private static final String COLOR_PATTERN = "^#[0-9A-Fa-f]{6}$";

    public record TagView(String id, String name, String color, int orderIndex) {}

    public record TagListResponse(List<TagView> items) {}

    /**
     * {@code conversationIds} — gán luôn các hội thoại này cho thẻ vừa tạo
     * (khối "Conversation labels" của màn tạo thẻ). Null hoặc rỗng = chỉ tạo thẻ.
     */
    public record CreateTagRequest(
            @NotBlank @Size(max = 50) String name,
            @NotBlank @Pattern(regexp = COLOR_PATTERN) String color,
            List<String> conversationIds
    ) {}

    public record UpdateTagRequest(
            @NotBlank @Size(max = 50) String name,
            @NotBlank @Pattern(regexp = COLOR_PATTERN) String color
    ) {}

    /** Thứ tự mới, đủ toàn bộ thẻ của user — vị trí trong danh sách là order_index. */
    public record ReorderTagsRequest(@NotNull List<String> tagIds) {}

    /** Tập hội thoại gán cho thẻ sau khi sửa; hội thoại không còn trong tập sẽ bị gỡ thẻ. */
    public record SetTagConversationsRequest(@NotNull List<String> conversationIds) {}

    /** {@code unassignedConversations} — số hội thoại bị gỡ phân loại khi xoá thẻ. */
    public record DeleteTagResponse(int unassignedConversations) {}
}
