package com.example.chat.avatar;

import java.util.List;

/**
 * Các cỡ render-ready của ảnh bìa hồ sơ — luôn tỉ lệ 3:1.
 *
 * <p>{@link #REGULAR} đủ nét cho popup hồ sơ (~400px logic × màn 2x);
 * {@link #LARGE} cho màn rộng / màn mật độ điểm ảnh cao.
 */
public enum CoverSizes {
    REGULAR(720),
    LARGE(1500);

    public static final List<CoverSizes> ALL = List.of(REGULAR, LARGE);

    /** Chiều rộng chia chiều cao. */
    public static final int ASPECT_RATIO = 3;

    private final int width;

    CoverSizes(int width) {
        this.width = width;
    }

    public int width() {
        return width;
    }

    public int height() {
        return width / ASPECT_RATIO;
    }

    /** Tên cuối của object key: "720", "1500". */
    public String fileNamePart() {
        return String.valueOf(width);
    }
}
