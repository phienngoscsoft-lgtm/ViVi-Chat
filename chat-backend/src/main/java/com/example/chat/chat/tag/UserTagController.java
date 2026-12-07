package com.example.chat.chat.tag;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Feature 028 — CRUD thẻ phân loại hội thoại ("Quản lý thẻ phân loại").
 *
 * Thẻ là dữ liệu riêng của người gọi; mọi endpoint đều suy ra chủ sở hữu từ
 * token, không nhận userId từ client.
 */
@RestController
@RequestMapping("/api/tags")
public class UserTagController {

    private final UserTagService tagService;

    public UserTagController(UserTagService tagService) {
        this.tagService = tagService;
    }

    @GetMapping
    public UserTagDtos.TagListResponse list(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return tagService.listForUser(requireUserId(userId));
    }

    @PostMapping
    public UserTagDtos.TagView create(
            @Valid @RequestBody UserTagDtos.CreateTagRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return tagService.create(requireUserId(userId), body);
    }

    @PutMapping("/order")
    public UserTagDtos.TagListResponse reorder(
            @Valid @RequestBody UserTagDtos.ReorderTagsRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return tagService.reorder(requireUserId(userId), body.tagIds());
    }

    @PutMapping("/{tagId}")
    public UserTagDtos.TagView update(
            @PathVariable String tagId,
            @Valid @RequestBody UserTagDtos.UpdateTagRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return tagService.update(requireUserId(userId), tagId, body);
    }

    @DeleteMapping("/{tagId}")
    public UserTagDtos.DeleteTagResponse delete(
            @PathVariable String tagId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return tagService.delete(requireUserId(userId), tagId);
    }

    /** Đặt lại trọn bộ hội thoại mang thẻ này — idempotent, gọi lại cùng danh sách không đổi gì. */
    @PutMapping("/{tagId}/conversations")
    public void setConversations(
            @PathVariable String tagId,
            @Valid @RequestBody UserTagDtos.SetTagConversationsRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        tagService.setConversations(requireUserId(userId), tagId, body.conversationIds());
    }

    private String requireUserId(String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return userId;
    }
}
