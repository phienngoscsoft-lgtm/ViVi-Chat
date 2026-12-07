-- V12 — Feature 011 — Sticker Pack
-- Thêm 2 bảng (sticker_packs, stickers) + 1 cột messages.sticker_id (soft ref).

CREATE TABLE sticker_packs (
    id           VARCHAR(64) PRIMARY KEY,
    slug         VARCHAR(64) UNIQUE NOT NULL,
    name         VARCHAR(120) NOT NULL,
    cover_url    VARCHAR(500) NOT NULL,
    sort_order   INT NOT NULL DEFAULT 0,
    active       BOOLEAN NOT NULL DEFAULT true,
    version      INT NOT NULL DEFAULT 1,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_sticker_packs_active_sort
    ON sticker_packs(sort_order)
    WHERE active = true;

CREATE TABLE stickers (
    id           VARCHAR(64) PRIMARY KEY,
    pack_id      VARCHAR(64) NOT NULL
                   REFERENCES sticker_packs(id) ON DELETE CASCADE,
    sort_order   INT NOT NULL DEFAULT 0,
    url          VARCHAR(500) NOT NULL,
    mime         VARCHAR(64) NOT NULL,
    width        INT NOT NULL,
    height       INT NOT NULL,
    created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_stickers_pack_sort
    ON stickers(pack_id, sort_order);

-- messages.sticker_id KHÔNG có FK constraint (soft reference):
-- cho phép admin hard-delete sticker mà không cascade phá tin cũ;
-- tin cũ render fallback "Sticker không khả dụng" qua client logic.
ALTER TABLE messages
    ADD COLUMN sticker_id VARCHAR(64);
