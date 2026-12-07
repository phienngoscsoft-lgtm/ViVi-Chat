-- V37 — DB-03: index hỗ trợ GC device_tokens theo last_seen_at.
-- Job DeviceTokenGcJob xoá các token nguội (last_seen_at < cutoff); index này
-- tránh seq scan khi bảng lớn. (outbox_events / background_tasks đã có sẵn
-- index (status, created_at) nên không cần thêm.)
CREATE INDEX idx_device_tokens_last_seen_at ON device_tokens(last_seen_at);
