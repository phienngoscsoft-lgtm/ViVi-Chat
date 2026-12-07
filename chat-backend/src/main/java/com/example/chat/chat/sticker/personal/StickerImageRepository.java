package com.example.chat.chat.sticker.personal;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/**
 * Feature 039 — Ảnh sticker cá nhân theo hash nội dung.
 *
 * <p>Mọi thao tác thêm/xoá ảnh phải chạy dưới {@link PersonalStickerLocks#lockImage}:
 * bên xoá kiểm "còn ai dùng" rồi xoá object + dòng, bên tạo thêm lại dòng + object —
 * hai việc đó mà xen nhau thì có sticker trỏ vào object đã mất.
 */
public interface StickerImageRepository extends JpaRepository<StickerImageEntity, String> {

    /** Còn sticker nào (của bất kỳ ai, đang có hay đã ẩn) dùng ảnh này không. */
    @Query(value = "SELECT EXISTS (SELECT 1 FROM stickers WHERE image_hash = :hash)", nativeQuery = true)
    boolean isReferencedByAnySticker(@Param("hash") String hash);
}
