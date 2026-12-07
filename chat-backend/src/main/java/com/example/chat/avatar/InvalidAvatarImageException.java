package com.example.chat.avatar;

import com.example.chat.common.ApiException;
import org.springframework.http.HttpStatus;

/**
 * Feature 015 — File có MIME đúng nhưng nội dung không decode được như ảnh
 * (corrupt / spoofed). Map 400 INVALID_IMAGE.
 */
public class InvalidAvatarImageException extends ApiException {
    public InvalidAvatarImageException(String message) {
        super(HttpStatus.BAD_REQUEST, "INVALID_IMAGE", message);
    }

    public InvalidAvatarImageException(String message, Throwable cause) {
        super(HttpStatus.BAD_REQUEST, "INVALID_IMAGE", message);
        initCause(cause);
    }
}
