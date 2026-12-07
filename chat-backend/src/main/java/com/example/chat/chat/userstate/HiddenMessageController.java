package com.example.chat.chat.userstate;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

/**
 * Delete-for-me persist:
 *   POST   /api/chat/messages/{messageId}/hide-for-me      → 204 (single)
 *   POST   /api/chat/messages/hide-for-me/batch            → 200 + hiddenCount
 *   DELETE /api/chat/messages/{messageId}/hide-for-me      → 204 (hoàn tác single)
 *   POST   /api/chat/messages/hide-for-me/undo             → 200 + restoredCount
 *
 * Hoàn tác chỉ đảo thao tác ẩn của chính caller (dùng cho nút "Hoàn tác" ngay
 * sau khi xoá); không phục hồi tin đã bị người gửi thu hồi hay xoá cứng.
 */
@RestController
public class HiddenMessageController {

    private final HiddenMessageService hideService;

    public HiddenMessageController(HiddenMessageService hideService) {
        this.hideService = hideService;
    }

    @PostMapping("/api/chat/messages/{messageId}/hide-for-me")
    public ResponseEntity<Void> hideSingle(
            @PathVariable String messageId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        hideService.hideSingle(userId, messageId);
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/api/chat/messages/hide-for-me/batch")
    public HiddenDtos.HideBatchResponse hideBatch(
            @Valid @RequestBody HiddenDtos.HideBatchRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return hideService.hideBatch(userId, body.messageIds());
    }

    @DeleteMapping("/api/chat/messages/{messageId}/hide-for-me")
    public ResponseEntity<Void> unhideSingle(
            @PathVariable String messageId,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        hideService.unhideBatch(userId, List.of(messageId));
        return ResponseEntity.noContent().build();
    }

    @PostMapping("/api/chat/messages/hide-for-me/undo")
    public HiddenDtos.UnhideBatchResponse unhideBatch(
            @Valid @RequestBody HiddenDtos.UnhideBatchRequest body,
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        if (userId == null) throw ApiException.unauthorized("Missing or invalid token");
        return hideService.unhideBatch(userId, body.messageIds());
    }
}
