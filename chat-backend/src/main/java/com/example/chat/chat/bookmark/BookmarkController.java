package com.example.chat.chat.bookmark;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class BookmarkController {

    private final BookmarkService bookmarkService;

    public BookmarkController(BookmarkService bookmarkService) {
        this.bookmarkService = bookmarkService;
    }

    @PutMapping("/api/chat/messages/{messageId}/bookmark")
    public BookmarkDtos.BookmarkState setBookmark(
            @PathVariable String messageId,
            @Valid @RequestBody BookmarkDtos.SetBookmarkRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return bookmarkService.setBookmark(userId, messageId, body.bookmarked());
    }

    @GetMapping("/api/me/bookmarks")
    public BookmarkDtos.BookmarkListResponse list(
            @RequestParam(required = false) Integer limit,
            @RequestParam(required = false) Long before,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return bookmarkService.list(userId, limit, before);
    }
}
