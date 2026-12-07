-- Feature 003 — Sửa FK cho message_forward_batches.caller_user_id để cascade
-- khi user bị xoá. V9 ban đầu không có ON DELETE CASCADE → test class khác
-- (xoá users trong @BeforeEach) bị FK constraint chặn.

ALTER TABLE message_forward_batches
    DROP CONSTRAINT message_forward_batches_caller_user_id_fkey,
    ADD CONSTRAINT message_forward_batches_caller_user_id_fkey
        FOREIGN KEY (caller_user_id) REFERENCES users(id) ON DELETE CASCADE;
