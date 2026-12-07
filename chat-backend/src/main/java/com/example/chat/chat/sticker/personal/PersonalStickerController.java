package com.example.chat.chat.sticker.personal;

import com.example.chat.auth.AuthFilter;
import com.example.chat.common.ApiException;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;

/**
 * Feature 039 — REST "Sticker của tôi" (contracts/personal-stickers-api.yaml).
 *
 * <ul>
 *   <li>{@code GET    /api/stickers/mine} — sticker đang có + hạn mức.</li>
 *   <li>{@code POST   /api/stickers/mine} — tạo từ ảnh (multipart {@code file}).</li>
 *   <li>{@code POST   /api/stickers/mine/from-message} — lưu từ một tin sticker cá nhân.</li>
 *   <li>{@code DELETE /api/stickers/mine/{stickerId}} — xoá khỏi bộ sưu tập.</li>
 * </ul>
 *
 * <p>Controller chỉ lấy người gọi từ JWT, chặn file quá cỡ trước khi nạp vào heap, rồi
 * giao cho {@link PersonalStickerService}.
 */
@RestController
@RequestMapping("/api/stickers/mine")
public class PersonalStickerController {

    private final PersonalStickerService service;
    private final PersonalStickerProperties props;

    public PersonalStickerController(PersonalStickerService service, PersonalStickerProperties props) {
        this.service = service;
        this.props = props;
    }

    @GetMapping
    public PersonalStickerDtos.ListResponse listMine(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId) {
        return service.listMine(requireUser(userId));
    }

    @PostMapping
    public PersonalStickerDtos.SaveResponse create(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @RequestParam("file") MultipartFile file) {
        return service.createFromUpload(requireUser(userId), readBytes(file));
    }

    @PostMapping("/from-message")
    public PersonalStickerDtos.SaveResponse saveFromMessage(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @Valid @RequestBody PersonalStickerDtos.SaveFromMessageRequest request) {
        return service.saveFromMessage(requireUser(userId), request.messageId());
    }

    @DeleteMapping("/{stickerId}")
    public ResponseEntity<Void> delete(
            @RequestAttribute(name = AuthFilter.USER_ID_ATTR, required = false) String userId,
            @PathVariable String stickerId) {
        service.deleteFromCollection(requireUser(userId), stickerId);
        return ResponseEntity.noContent().build();
    }

    private static String requireUser(String userId) {
        if (userId == null) {
            throw ApiException.unauthorized("Missing or invalid token");
        }
        return userId;
    }

    /**
     * Kiểm cỡ TRƯỚC khi nạp vào heap: multipart nhận tới 210MB (vì đường upload tệp đính
     * kèm cũ), còn sticker chỉ cho 5MB — đọc hết rồi mới kiểm là tự mời OOM.
     */
    private byte[] readBytes(MultipartFile file) {
        if (file == null || file.isEmpty()) {
            throw ApiException.badRequest("STICKER_INVALID_IMAGE", "Thiếu file ảnh");
        }
        if (file.getSize() > props.maxUploadBytes()) {
            throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "STICKER_FILE_TOO_LARGE",
                    "Ảnh vượt quá " + props.maxUploadBytes() / (1024 * 1024) + "MB");
        }
        try {
            return file.getBytes();
        } catch (IOException e) {
            throw ApiException.badRequest("STICKER_INVALID_IMAGE", "Không đọc được file ảnh");
        }
    }
}
