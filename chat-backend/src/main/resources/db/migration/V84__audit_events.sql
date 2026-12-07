-- V84 — Nhật ký kiểm toán (feature 042).
--
-- Mỗi dòng là một sự kiện bảo mật đã xảy ra (đăng nhập, đổi mật khẩu, thao tác
-- quản trị lên tài khoản). Bất biến: ứng dụng chỉ INSERT và tác vụ dọn hằng ngày
-- DELETE dòng quá hạn giữ (app.audit.retention-days, sàn 365 ngày theo yêu cầu
-- lưu nhật ký tối thiểu 12 tháng).
--
-- Không FK tới users: tài khoản có thể bị xoá thật sau này nhưng lịch sử phải còn,
-- nên giữ cả id lẫn tên tại thời điểm ghi.

CREATE TABLE audit_events (
    id              BIGSERIAL    PRIMARY KEY,
    occurred_at     TIMESTAMPTZ  NOT NULL,
    action          VARCHAR(64)  NOT NULL,
    outcome         VARCHAR(16)  NOT NULL,
    actor_user_id   VARCHAR(40),
    actor_username  VARCHAR(64),
    target_user_id  VARCHAR(40),
    target_label    VARCHAR(255),
    detail          VARCHAR(500),
    ip_address      VARCHAR(64),
    user_agent      VARCHAR(255),
    CONSTRAINT audit_events_outcome_check CHECK (outcome IN ('SUCCESS', 'FAILURE'))
);

CREATE INDEX audit_events_occurred_at_idx ON audit_events (occurred_at DESC);
CREATE INDEX audit_events_actor_idx ON audit_events (actor_user_id, occurred_at DESC);
CREATE INDEX audit_events_target_idx ON audit_events (target_user_id, occurred_at DESC);
CREATE INDEX audit_events_action_idx ON audit_events (action, occurred_at DESC);
