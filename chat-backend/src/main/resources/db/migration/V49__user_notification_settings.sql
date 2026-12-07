-- V49 — Cài đặt thông báo cấp người dùng.
--
-- Trước V49 ba công tắc trong màn Cài đặt (phát âm thanh / hiển thị thông báo /
-- xem trước nội dung) chỉ nằm trong SharedPreferences của từng máy. Backend
-- không biết, nên khi app ở nền hoặc bị kill thì push FCM vẫn kêu và vẫn hiện
-- đầy đủ nội dung tin — đúng cái người dùng vừa tắt.
--
-- Lưu ở server để (1) push nền tôn trọng cài đặt, (2) cài đặt theo tài khoản
-- chứ không theo thiết bị.

CREATE TABLE user_notification_settings (
    user_id            VARCHAR(40) PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    show_notifications BOOLEAN     NOT NULL DEFAULT TRUE,
    preview_message    BOOLEAN     NOT NULL DEFAULT TRUE,
    play_sound         BOOLEAN     NOT NULL DEFAULT TRUE,
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Không seed dòng cho user hiện có: thiếu dòng = mặc định bật cả ba (xem
-- UserNotificationSettings.DEFAULT). Dòng chỉ sinh ra khi người dùng thực sự
-- đổi cài đặt lần đầu.
