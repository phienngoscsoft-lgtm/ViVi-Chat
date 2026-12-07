-- Feature 015 — Avatar cho User & Group.
--
-- Schema strategy: thay vì 2 bảng riêng `user_avatars`/`room_avatars`, ta lưu
-- "current active avatar" thẳng trên `users` và `conversations` qua 2 cột mới
-- (`avatar_base_key` + `avatar_mime`). Cột `avatar_url` cũ vẫn giữ trong
-- conversations/users để tránh phá hoại migration; service không dùng nó nữa.
-- Bảng `avatar_trash` chỉ chứa các version đã bị thay thế hoặc xoá, chờ GC
-- job (Phase 6) quét và xoá vật lý sau `app.avatar.gc.grace-period`.

-- ============================================================================
-- USERS — avatar columns
-- ============================================================================
ALTER TABLE users
    ADD COLUMN avatar_base_key TEXT,
    ADD COLUMN avatar_mime     TEXT;

ALTER TABLE users
    ADD CONSTRAINT users_avatar_mime_check
        CHECK (avatar_mime IS NULL
               OR avatar_mime IN ('image/jpeg', 'image/png', 'image/webp'));

-- Đảm bảo cặp (base_key, mime) đồng bộ: hoặc cả hai NULL, hoặc cả hai NOT NULL.
ALTER TABLE users
    ADD CONSTRAINT users_avatar_pair_check
        CHECK ((avatar_base_key IS NULL AND avatar_mime IS NULL)
               OR (avatar_base_key IS NOT NULL AND avatar_mime IS NOT NULL));

-- ============================================================================
-- CONVERSATIONS — avatar columns (dùng chung cho room; DM dùng avatar đối phương)
-- ============================================================================
ALTER TABLE conversations
    ADD COLUMN avatar_base_key TEXT,
    ADD COLUMN avatar_mime     TEXT;

ALTER TABLE conversations
    ADD CONSTRAINT conversations_avatar_mime_check
        CHECK (avatar_mime IS NULL
               OR avatar_mime IN ('image/jpeg', 'image/png', 'image/webp'));

ALTER TABLE conversations
    ADD CONSTRAINT conversations_avatar_pair_check
        CHECK ((avatar_base_key IS NULL AND avatar_mime IS NULL)
               OR (avatar_base_key IS NOT NULL AND avatar_mime IS NOT NULL));

-- ============================================================================
-- AVATAR_TRASH — version cũ chờ GC (FR-019: giữ ≥ 24h trước khi xoá vật lý)
-- ============================================================================
CREATE TABLE avatar_trash (
    id         TEXT        PRIMARY KEY,
    scope      TEXT        NOT NULL,
    base_key   TEXT        NOT NULL,
    mime       TEXT        NOT NULL,
    trashed_at TIMESTAMPTZ NOT NULL DEFAULT now(),

    CONSTRAINT avatar_trash_scope_check
        CHECK (scope IN ('user', 'room')),
    CONSTRAINT avatar_trash_mime_check
        CHECK (mime IN ('image/jpeg', 'image/png', 'image/webp'))
);

-- Partial index tăng tốc GC scan: chỉ duyệt rows có `trashed_at` cũ.
CREATE INDEX idx_avatar_trash_trashed_at ON avatar_trash (trashed_at);
