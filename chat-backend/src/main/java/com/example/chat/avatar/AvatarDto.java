package com.example.chat.avatar;

/**
 * Feature 015 — DTO chứa URL của 4 size avatar.
 *
 * <p>Trả về trong response của user/room/member/conversation. Khi entity chưa
 * có avatar, field {@code avatar} là {@code null} (không serialize empty DTO).
 *
 * @param smallUrl   64 px — bubble tin nhắn.
 * @param mediumUrl  128 px — chat list, member list, header chat.
 * @param largeUrl   256 px — trang Hồ sơ, Quản lý nhóm.
 * @param xlargeUrl  512 px — avatar fullscreen / preview.
 */
public record AvatarDto(
        String smallUrl,
        String mediumUrl,
        String largeUrl,
        String xlargeUrl
) {

    /**
     * Sinh DTO từ base_key + mime + cấu hình.
     *
     * <p>Object key pattern: {@code {scope}/{baseKey}/{size}.{ext}} — không có
     * prefix bucket trong path vì publicBaseUrl đã bao gồm bucket. Xem
     * {@link #extOf(String)} cho map mime → extension.
     *
     * @param scope         "user" hoặc "room"
     * @param baseKey       UUID-string lưu ở DB
     * @param mime          MIME của file gốc (image/jpeg|png|webp)
     * @param publicBaseUrl prefix URL (vd "http://localhost:9000/avatars")
     */
    public static AvatarDto of(String scope, String baseKey, String mime, String publicBaseUrl) {
        String ext = extOf(mime);
        String prefix = stripTrailingSlash(publicBaseUrl) + "/" + scope + "/" + baseKey;
        return new AvatarDto(
                prefix + "/" + AvatarSizes.SMALL.fileNamePart()  + "." + ext,
                prefix + "/" + AvatarSizes.MEDIUM.fileNamePart() + "." + ext,
                prefix + "/" + AvatarSizes.LARGE.fileNamePart()  + "." + ext,
                prefix + "/" + AvatarSizes.XLARGE.fileNamePart() + "." + ext);
    }

    /**
     * Sinh DTO nếu cả {@code baseKey} và {@code mime} đều non-null. Ngược lại trả
     * {@code null} — nghĩa là entity không có avatar và client phải render fallback.
     */
    public static AvatarDto ofNullable(String scope, String baseKey, String mime, String publicBaseUrl) {
        if (baseKey == null || mime == null) {
            return null;
        }
        return of(scope, baseKey, mime, publicBaseUrl);
    }

    public static String extOf(String mime) {
        return switch (mime) {
            case "image/jpeg" -> "jpg";
            case "image/png"  -> "png";
            case "image/webp" -> "webp";
            default -> throw new IllegalArgumentException("Unsupported avatar mime: " + mime);
        };
    }

    private static String stripTrailingSlash(String url) {
        if (url == null) return "";
        return url.endsWith("/") ? url.substring(0, url.length() - 1) : url;
    }
}
