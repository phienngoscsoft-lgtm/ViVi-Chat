package com.example.chat.chat.note;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/**
 * Feature 027 — ghi chú trong hội thoại, hiển thị ở "Bảng tin hội thoại".
 */
@RestController
@RequestMapping("/api/notes")
public class NoteController {

    private final NoteService noteService;

    public NoteController(NoteService noteService) {
        this.noteService = noteService;
    }

    /** Tạo ghi chú → trả về ghi chú vừa tạo. */
    @PostMapping
    public NoteDtos.NoteView create(
            @Valid @RequestBody NoteDtos.CreateNoteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return noteService.create(userId, body);
    }

    /**
     * Ghi chú của một hội thoại, mới nhất trước. Truyền {@code conversationId}
     * (nhóm) hoặc {@code peerId} (tin nhắn riêng).
     */
    @GetMapping
    public List<NoteDtos.NoteView> list(
            @RequestParam(required = false) String conversationId,
            @RequestParam(required = false) String peerId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return noteService.listForBoard(userId, conversationId, peerId);
    }

    /** Sửa nội dung ghi chú — chỉ tác giả. */
    @PutMapping("/{id}")
    public NoteDtos.NoteView update(
            @PathVariable String id,
            @Valid @RequestBody NoteDtos.UpdateNoteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return noteService.update(userId, id, body.content());
    }

    /** Ghim / bỏ ghim ghi chú lên đầu bảng tin — tác giả hoặc quản trị viên nhóm. */
    @PutMapping("/{id}/pin")
    public NoteDtos.NoteView setPinned(
            @PathVariable String id,
            @Valid @RequestBody NoteDtos.PinNoteRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return noteService.setPinned(userId, id, body.pinned());
    }

    /** Xoá ghi chú — tác giả hoặc quản trị viên nhóm. */
    @DeleteMapping("/{id}")
    public void delete(
            @PathVariable String id,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId
    ) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        noteService.delete(userId, id);
    }
}
