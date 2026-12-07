package com.example.chat.chat.sticker;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

import java.util.List;
import java.util.Optional;

/**
 * Feature 011 — Repository sticker. Truy vấn theo pack + ordering chuẩn
 * cho picker; `findById` chuẩn để service load khi validate send.
 *
 * <p>Feature 039 — Thêm truy vấn sticker cá nhân. Ba lệnh ghi (đánh dấu đã gửi, xoá
 * hẳn, ẩn) đều là câu lệnh có điều kiện một bước chứ không đọc-rồi-ghi: Postgres giữ
 * khoá dòng tới hết transaction và đánh giá lại WHERE sau khi chờ khoá, nên gửi và xoá
 * chạy song song không bao giờ xoá hẳn một sticker vừa được gửi.
 */
public interface StickerRepository extends JpaRepository<StickerEntity, String> {

    List<StickerEntity> findByPackIdOrderBySortOrderAsc(String packId);

    long countByPackId(String packId);

    /** "Của tôi": sticker đang có của {@code ownerId}, mới thêm/khôi phục trước. */
    @Query("""
            select s from StickerEntity s
            where s.ownerUserId = :ownerId and s.hiddenAt is null
            order by s.collectedAt desc
            """)
    List<StickerEntity> findActivePersonal(@Param("ownerId") String ownerId);

    /** Số sticker đang có — so với trần {@code max-active-per-user}. */
    @Query("select count(s) from StickerEntity s where s.ownerUserId = :ownerId and s.hiddenAt is null")
    long countActivePersonal(@Param("ownerId") String ownerId);

    /** Sticker (đang có hoặc đã ẩn) của {@code ownerId} dùng ảnh {@code imageHash}. */
    Optional<StickerEntity> findByOwnerUserIdAndImageHash(String ownerId, String imageHash);

    /**
     * Đánh dấu "đã từng gửi" khi chủ gửi sticker đang có. Trả 0 nếu sticker đã bị ẩn.
     * Ghi đè bằng COALESCE để lần gửi sau không đổi mốc lần đầu.
     */
    @Modifying
    @Query(value = """
            UPDATE stickers SET first_sent_at = COALESCE(first_sent_at, now())
            WHERE id = :id AND owner_user_id = :senderId AND hidden_at IS NULL
            """, nativeQuery = true)
    int markPersonalSent(@Param("id") String id, @Param("senderId") String senderId);

    /** Xoá hẳn sticker đang có mà CHƯA từng gửi. Trả 0 nếu đã gửi, đã ẩn hoặc không phải của mình. */
    @Modifying
    @Query(value = """
            DELETE FROM stickers
            WHERE id = :id AND owner_user_id = :ownerId
              AND hidden_at IS NULL AND first_sent_at IS NULL
            """, nativeQuery = true)
    int deleteUnsentPersonal(@Param("id") String id, @Param("ownerId") String ownerId);

    /** Ẩn sticker đang có khỏi bộ sưu tập; dòng giữ lại để tin cũ vẫn render. */
    @Modifying
    @Query(value = """
            UPDATE stickers SET hidden_at = now()
            WHERE id = :id AND owner_user_id = :ownerId AND hidden_at IS NULL
            """, nativeQuery = true)
    int hidePersonal(@Param("id") String id, @Param("ownerId") String ownerId);
}
