package com.example.chat.avatar;

import java.util.List;

/**
 * Feature 015 — 4 kích thước render-ready cho avatar (FR-006).
 *
 * <p>Mỗi avatar khi upload sẽ được resize ra đúng 4 size dưới đây. Tên size
 * vừa là khoá vật lý (object key path), vừa là tên field trong {@code AvatarDto}.
 *
 * <p>Quy tắc map size → vị trí UI: xem {@code research.md} mục R6.
 */
public enum AvatarSizes {
    SMALL(64),
    MEDIUM(128),
    LARGE(256),
    XLARGE(512);

    public static final List<AvatarSizes> ALL = List.of(SMALL, MEDIUM, LARGE, XLARGE);

    private final int pixels;

    AvatarSizes(int pixels) {
        this.pixels = pixels;
    }

    public int pixels() {
        return pixels;
    }

    /** Tên cuối của object key: "64", "128", "256", "512". */
    public String fileNamePart() {
        return String.valueOf(pixels);
    }
}
