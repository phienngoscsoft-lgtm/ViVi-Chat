package com.example.chat.avatar;

import com.example.chat.common.ApiException;
import org.springframework.http.HttpStatus;

/**
 * Feature 015 — File upload không phải JPEG/PNG/WebP (sau khi detect magic bytes).
 * Map 400 UNSUPPORTED_MEDIA_TYPE. FR-003.
 */
public class UnsupportedAvatarMimeException extends ApiException {
    public UnsupportedAvatarMimeException(String detectedMime) {
        super(HttpStatus.BAD_REQUEST, "UNSUPPORTED_MEDIA_TYPE",
                "Chỉ chấp nhận ảnh JPG/PNG/WebP (phát hiện: " + detectedMime + ")");
    }
}
