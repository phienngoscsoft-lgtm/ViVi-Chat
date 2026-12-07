-- V54 — Lưu trạng thái chuyển sang mục Khác (is_moved_to_khac) per-user vào Database.

ALTER TABLE conversation_members
    ADD COLUMN is_moved_to_khac BOOLEAN NOT NULL DEFAULT FALSE;
