-- Feature 037 — Chế độ phê duyệt thành viên mới.

-- 1) Cờ thứ 8 của cấu hình nhóm (029).
--
-- DEFAULT true và ADD COLUMN ... DEFAULT tự điền true cho MỌI hàng cũ (FR-002):
-- tính năng này mở quyền "thêm thành viên" cho thành viên thường, nên để không
-- nhóm nào bị nới quyền âm thầm, mặc định phải là "người thành viên thường thêm
-- vào phải chờ trưởng/phó nhóm duyệt". Nhóm thiếu hàng room_settings đọc ra mặc
-- định từ RoomSettingsEntity — giá trị khởi tạo ở đó cũng phải là true.
ALTER TABLE room_settings
    ADD COLUMN require_member_approval boolean NOT NULL DEFAULT true;

COMMENT ON COLUMN room_settings.require_member_approval IS
    'Feature 037 — true: người do thành viên thường thêm phải chờ duyệt. Mặc định true để không nới quyền âm thầm';

-- 2) Yêu cầu tham gia đang chờ duyệt.
--
-- Chỉ chứa yêu cầu CHƯA xử lý: duyệt, từ chối hay huỷ đều xoá hàng (research.md
-- QĐ-1). Không có cột trạng thái nên mọi truy vấn đọc đều là "đang chờ", và khoá
-- chính theo cặp bảo đảm mỗi người tối đa một yêu cầu trong một nhóm (FR-016).
CREATE TABLE room_join_requests (
    conversation_id varchar(40) NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    user_id         varchar(40) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    -- NULL khi tài khoản người đề xuất bị xoá hẳn: yêu cầu vẫn còn giá trị, quyết
    -- định là của trưởng/phó nhóm.
    requested_by    varchar(40) REFERENCES users(id) ON DELETE SET NULL,
    requested_at    timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (conversation_id, user_id)
);

-- Danh sách duyệt đọc theo nhóm, cũ nhất trước (FR-010).
CREATE INDEX idx_room_join_requests_room_time
    ON room_join_requests (conversation_id, requested_at);

COMMENT ON TABLE room_join_requests IS
    'Feature 037 — người được thành viên thường đề xuất vào nhóm, đang chờ trưởng/phó nhóm duyệt';
