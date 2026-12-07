package com.example.chat.avatar;

/**
 * URL các cỡ ảnh bìa hồ sơ. {@code null} ở chỗ dùng = người dùng chưa đặt ảnh bìa.
 *
 * @param regularUrl 720×240 — popup hồ sơ.
 * @param largeUrl   1500×500 — màn rộng / mật độ điểm ảnh cao.
 */
public record CoverDto(String regularUrl, String largeUrl) {

    /** Thư mục gốc của ảnh bìa trong bucket ảnh hồ sơ (cũng là scope trong avatar_trash). */
    public static final String SCOPE = AvatarTrashEntity.SCOPE_COVER;

    /**
     * Sinh DTO nếu cả {@code baseKey} và {@code mime} đều non-null; ngược lại {@code null}.
     */
    public static CoverDto ofNullable(String baseKey, String mime, String publicBaseUrl) {
        if (baseKey == null || mime == null) {
            return null;
        }
        String prefix = stripTrailingSlash(publicBaseUrl) + "/";
        return new CoverDto(
                prefix + objectKeyOf(baseKey, mime, CoverSizes.REGULAR),
                prefix + objectKeyOf(baseKey, mime, CoverSizes.LARGE));
    }

    /**
     * Object key của một cỡ: {@code cover/{baseKey}/{width}.{ext}} — không kèm bucket.
     * Một nguồn duy nhất cho upload, sinh URL và GC xoá ảnh cũ.
     */
    public static String objectKeyOf(String baseKey, String mime, CoverSizes size) {
        return SCOPE + "/" + baseKey + "/" + size.fileNamePart() + "." + AvatarDto.extOf(mime);
    }

    private static String stripTrailingSlash(String url) {
        if (url == null) return "";
        return url.endsWith("/") ? url.substring(0, url.length() - 1) : url;
    }
}
