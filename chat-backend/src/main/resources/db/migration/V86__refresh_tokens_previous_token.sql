-- V86 — Nhớ refresh token LIỀN TRƯỚC của mỗi phiên, để máy mất phản hồi refresh
-- không bị đăng xuất.
--
-- Refresh token xoay vòng: mỗi lượt refresh máy chủ thay token cũ bằng token mới. Nếu
-- phản hồi chứa token mới không về tới máy (mạng chập chờn, iOS treo app ngay lúc đó,
-- app bị tắt trước khi kịp lưu) thì máy vẫn cầm token cũ — đã chết — và lần mở app
-- sau bị đá ra màn đăng nhập. Prod 12/2026: một iPhone mất phiên 5 lần trong 9 ngày,
-- mỗi phiên mồ côi còn chiếm một suất trong giới hạn thiết bị suốt 30 ngày.
--
-- Giờ token cũ được giữ lại (bản băm, như token_hash — V74) tới lượt xoay vòng kế
-- tiếp bằng token mới. Máy gửi token liền trước thì nhận lại cặp token mới của CHÍNH
-- phiên đó thay vì 401. Không giới hạn thời gian: máy thường chỉ phát hiện mất token
-- vào lần mở app sau, có khi qua đêm.
--
-- NULL với phiên chưa xoay vòng lần nào, và với mọi phiên có từ trước bản này.

ALTER TABLE refresh_tokens ADD COLUMN IF NOT EXISTS previous_token_hash varchar(64);

CREATE UNIQUE INDEX IF NOT EXISTS uq_refresh_tokens_previous_token_hash
    ON refresh_tokens (previous_token_hash) WHERE previous_token_hash IS NOT NULL;

COMMENT ON COLUMN refresh_tokens.previous_token_hash IS
    'SHA-256 của refresh token liền trước của phiên. Máy mất phản hồi refresh gửi token này để lấy lại phiên. NULL = chưa xoay vòng.';
