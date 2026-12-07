package com.example.chat.avatar;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import com.example.chat.common.ratelimit.RateLimit;
import com.example.chat.common.ratelimit.RateLimitType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;

/**
 * Feature 015 — REST endpoints cho avatar.
 *
 * <ul>
 *   <li>{@code POST   /api/me/avatar} — user upload avatar của chính mình.</li>
 *   <li>{@code DELETE /api/me/avatar} — user xoá avatar của chính mình.</li>
 *   <li>{@code POST   /api/rooms/{roomId}/avatar} — admin upload avatar nhóm.</li>
 *   <li>{@code DELETE /api/rooms/{roomId}/avatar} — admin xoá avatar nhóm.</li>
 *   <li>{@code POST   /api/me/cover} — user đặt ảnh bìa hồ sơ của chính mình.</li>
 *   <li>{@code DELETE /api/me/cover} — user gỡ ảnh bìa hồ sơ của chính mình.</li>
 * </ul>
 *
 * <p>Controller chỉ làm 2 việc: lấy currentUserId từ JWT filter (kiểm tra
 * non-null) + nhận MultipartFile rồi delegate sang {@link AvatarService}. Mọi
 * validate (size, mime, magic-bytes) + business (permission, trash, publish)
 * nằm trong service.
 */
@RestController
@RequestMapping("/api")
public class AvatarController {

    private final AvatarService avatarService;
    private final CoverService coverService;
    private final AvatarProperties avatarProps;

    public AvatarController(AvatarService avatarService,
                            CoverService coverService,
                            AvatarProperties avatarProps) {
        this.avatarService = avatarService;
        this.coverService = coverService;
        this.avatarProps = avatarProps;
    }

    // ════════════════════════════════════════════════════════════════════
    // USER avatar
    // ════════════════════════════════════════════════════════════════════

    @PostMapping("/me/avatar")
    @RateLimit(type = RateLimitType.USER, capacity = 10, refillTokens = 10, refillSeconds = 60)
    public AvatarDto uploadMyAvatar(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @RequestParam("file") MultipartFile file) {
        requireUser(userId);
        return avatarService.uploadUserAvatar(userId, readBytes(file), file.getContentType());
    }

    @DeleteMapping("/me/avatar")
    public ResponseEntity<Void> deleteMyAvatar(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        avatarService.deleteUserAvatar(userId);
        return ResponseEntity.noContent().build();
    }

    // ════════════════════════════════════════════════════════════════════
    // ROOM avatar (admin only — guard ở service)
    // ════════════════════════════════════════════════════════════════════

    @PostMapping("/rooms/{roomId}/avatar")
    @RateLimit(type = RateLimitType.USER, capacity = 10, refillTokens = 10, refillSeconds = 60)
    public AvatarDto uploadRoomAvatar(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @PathVariable String roomId,
            @RequestParam("file") MultipartFile file) {
        requireUser(userId);
        return avatarService.uploadRoomAvatar(userId, roomId, readBytes(file), file.getContentType());
    }

    @DeleteMapping("/rooms/{roomId}/avatar")
    public ResponseEntity<Void> deleteRoomAvatar(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @PathVariable String roomId) {
        requireUser(userId);
        avatarService.deleteRoomAvatar(userId, roomId);
        return ResponseEntity.noContent().build();
    }

    // ════════════════════════════════════════════════════════════════════
    // USER cover — ảnh bìa hồ sơ (chỉ chủ tài khoản tự đổi)
    // ════════════════════════════════════════════════════════════════════

    @PostMapping("/me/cover")
    @RateLimit(type = RateLimitType.USER, capacity = 10, refillTokens = 10, refillSeconds = 60)
    public CoverDto uploadMyCover(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @RequestParam("file") MultipartFile file) {
        requireUser(userId);
        return coverService.uploadMyCover(userId, readBytes(file), file.getContentType());
    }

    @DeleteMapping("/me/cover")
    public ResponseEntity<Void> deleteMyCover(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        requireUser(userId);
        coverService.deleteMyCover(userId);
        return ResponseEntity.noContent().build();
    }

    // ────────────────────────────────────────────────────────────────────
    // Helpers
    // ────────────────────────────────────────────────────────────────────

    private static void requireUser(String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
    }

    private byte[] readBytes(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw new InvalidAvatarImageException("Thiếu file upload");
        }
        // Kiểm trước khi nạp vào heap: multipart nhận tới 210MB (vì đường upload tệp
        // đính kèm cũ), còn avatar chỉ cho 5MB — đọc hết rồi mới kiểm là tự mời OOM (SEC-08).
        if (file.getSize() > avatarProps.maxBytes()) {
            throw new AvatarTooLargeException(avatarProps.maxBytes());
        }
        try {
            return file.getBytes();
        } catch (IOException e) {
            throw new InvalidAvatarImageException("Không đọc được file upload", e);
        }
    }
}
