package com.example.chat.chat.sticker;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 011 — Một bộ sticker do admin định nghĩa. Active flag để soft
 * disable (ẩn pack khỏi catalog mới mở; tin cũ vẫn render asset).
 */
@Entity
@Table(name = "sticker_packs")
public class StickerPackEntity {

    @Id
    private String id;

    @Column(nullable = false, length = 64, unique = true)
    private String slug;

    @Column(nullable = false, length = 120)
    private String name;

    @Column(name = "cover_url", nullable = false, length = 500)
    private String coverUrl;

    @Column(name = "sort_order", nullable = false)
    private int sortOrder;

    @Column(nullable = false)
    private boolean active;

    @Column(nullable = false)
    private int version;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt;

    protected StickerPackEntity() {}

    public StickerPackEntity(String id, String slug, String name, String coverUrl,
                             int sortOrder, boolean active, int version, Instant createdAt) {
        this.id = id;
        this.slug = slug;
        this.name = name;
        this.coverUrl = coverUrl;
        this.sortOrder = sortOrder;
        this.active = active;
        this.version = version;
        this.createdAt = createdAt;
    }

    public String getId() { return id; }
    public String getSlug() { return slug; }
    public String getName() { return name; }
    public String getCoverUrl() { return coverUrl; }
    public int getSortOrder() { return sortOrder; }
    public boolean isActive() { return active; }
    public int getVersion() { return version; }
    public Instant getCreatedAt() { return createdAt; }
}
