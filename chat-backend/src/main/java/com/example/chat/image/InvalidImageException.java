package com.example.chat.image;

/**
 * Ảnh không giải mã được, hoặc khai kích thước vượt trần. Không mang HTTP status:
 * mỗi module gọi {@link BoundedImageDecoder} tự đổi sang mã lỗi của mình (avatar:
 * {@code INVALID_IMAGE}, sticker: {@code STICKER_INVALID_IMAGE} / {@code STICKER_IMAGE_TOO_LARGE}).
 */
public class InvalidImageException extends RuntimeException {

    public enum Reason {
        /** Không có bộ đọc nào nhận nội dung, hoặc nội dung hỏng giữa chừng. */
        UNREADABLE,
        /** Header khai số điểm ảnh vượt trần — bị chặn trước khi giải mã. */
        TOO_MANY_PIXELS
    }

    private final Reason reason;

    private InvalidImageException(Reason reason, String message, Throwable cause) {
        super(message, cause);
        this.reason = reason;
    }

    static InvalidImageException unreadable(Throwable cause) {
        return new InvalidImageException(Reason.UNREADABLE, "Không đọc được nội dung ảnh", cause);
    }

    static InvalidImageException tooManyPixels(BoundedImageDecoder.ImageDimensions dimensions) {
        return new InvalidImageException(Reason.TOO_MANY_PIXELS,
                "Ảnh quá lớn (" + dimensions.width() + "×" + dimensions.height()
                        + " điểm ảnh), vui lòng chọn ảnh nhỏ hơn",
                null);
    }

    public Reason reason() {
        return reason;
    }
}
