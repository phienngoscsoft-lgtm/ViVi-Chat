package com.example.chat.chat.sticker;

import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

/**
 * Feature 011 — Repository pack. Catalog chỉ trả pack active; tin cũ
 * tham chiếu pack disable vẫn render qua URL trực tiếp ở sticker.
 */
public interface StickerPackRepository extends JpaRepository<StickerPackEntity, String> {

    List<StickerPackEntity> findByActiveTrueOrderBySortOrderAsc();

    Optional<StickerPackEntity> findByIdAndActiveTrue(String id);

    Optional<StickerPackEntity> findBySlugAndActiveTrue(String slug);
}
