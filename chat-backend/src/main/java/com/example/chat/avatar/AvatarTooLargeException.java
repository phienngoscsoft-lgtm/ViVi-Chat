package com.example.chat.avatar;

import com.example.chat.common.ApiException;
import org.springframework.http.HttpStatus;

/**
 * Feature 015 — File upload vượt {@code app.avatar.max-bytes} (FR-004: 5 MB).
 * Map 400 FILE_TOO_LARGE.
 */
public class AvatarTooLargeException extends ApiException {
    public AvatarTooLargeException(long maxBytes) {
        super(HttpStatus.BAD_REQUEST, "FILE_TOO_LARGE",
                "Ảnh tối đa " + (maxBytes / (1024 * 1024)) + " MB");
    }
}
