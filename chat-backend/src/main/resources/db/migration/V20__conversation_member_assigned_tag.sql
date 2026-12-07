-- V20 — Lưu thẻ phân loại hội thoại (Conversation Tagging) vào Database.
-- Thêm cột assigned_tag vào conversation_members để lưu offline-tag sang online-tag.

ALTER TABLE conversation_members
    ADD COLUMN assigned_tag VARCHAR(50) NULL;
