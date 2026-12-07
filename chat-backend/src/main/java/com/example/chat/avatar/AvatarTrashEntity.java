package com.example.chat.avatar;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import java.time.Instant;

/**
 * Feature 015 — Một version avatar đã bị thay thế hoặc xoá, đang chờ GC job
 * (Phase 6) xoá vật lý sau {@code app.avatar.gc.grace-period}. Lý do trì hoãn:
 * client có thể đang cache URL cũ, xoá ngay sẽ gây "ảnh vỡ".
 */
@Entity
@Table(name = "avatar_trash")
public class AvatarTrashEntity {

    public static final String SCOPE_USER = "user";
    public static final String SCOPE_ROOM = "room";
    /** Ảnh bìa hồ sơ — cỡ và đường dẫn object khác avatar, xem {@link CoverDto#objectKeyOf}. */
    public static final String SCOPE_COVER = "cover";

    @Id
    @Column(nullable = false)
    private String id;

    @Column(nullable = false)
    private String scope;

    @Column(name = "base_key", nullable = false)
    private String baseKey;

    @Column(nullable = false)
    private String mime;

    @Column(name = "trashed_at", nullable = false)
    private Instant trashedAt;

    protected AvatarTrashEntity() {}

    public AvatarTrashEntity(String id, String scope, String baseKey, String mime, Instant trashedAt) {
        this.id = id;
        this.scope = scope;
        this.baseKey = baseKey;
        this.mime = mime;
        this.trashedAt = trashedAt;
    }

    public String getId() { return id; }
    public String getScope() { return scope; }
    public String getBaseKey() { return baseKey; }
    public String getMime() { return mime; }
    public Instant getTrashedAt() { return trashedAt; }
}
