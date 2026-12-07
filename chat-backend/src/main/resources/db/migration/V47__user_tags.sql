-- V47 — Feature 028: Quản lý thẻ phân loại hội thoại.
--
-- Trước đây thẻ là 6 chuỗi hard-code ở frontend, backend chỉ lưu TÊN thẻ vào
-- conversation_members.assigned_tag. Cách đó không cho đổi tên / đổi màu / thêm
-- thẻ: đổi tên là mất luôn liên kết với các hội thoại đã gán.
--
-- Từ V47 thẻ trở thành thực thể riêng của từng user, và hội thoại tham chiếu
-- thẻ qua id — đổi tên/màu không ảnh hưởng phần đã gán.

CREATE TABLE user_tags (
    id          VARCHAR(40)  PRIMARY KEY,
    user_id     VARCHAR(40)  NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name        VARCHAR(50)  NOT NULL,
    color       VARCHAR(9)   NOT NULL,
    order_index INT          NOT NULL,
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- Trùng tên trong cùng một user là lỗi người dùng (hai thẻ "Công việc" không
-- phân biệt được ở menu gán thẻ) — chặn ngay ở DB, không phân biệt hoa thường.
CREATE UNIQUE INDEX uq_user_tags_user_name ON user_tags (user_id, lower(name));

-- Danh sách thẻ luôn đọc theo thứ tự người dùng tự sắp.
CREATE INDEX idx_user_tags_user_order ON user_tags (user_id, order_index);

-- Seed 6 thẻ mặc định cho user đã có, giữ nguyên tên + màu frontend đang dùng
-- để dữ liệu đã gán backfill khớp được.
INSERT INTO user_tags (id, user_id, name, color, order_index)
SELECT 'tag_' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 26)),
       u.id, d.name, d.color, d.order_index
FROM users u
CROSS JOIN (VALUES
    ('Khách hàng',  '#FF424E', 0),
    ('Gia đình',    '#F43F5E', 1),
    ('Công việc',   '#FF9800', 2),
    ('Bạn bè',      '#FFD600', 3),
    ('Trả lời sau', '#10B981', 4),
    ('Đồng nghiệp', '#0068FF', 5)
) AS d(name, color, order_index);

-- ON DELETE SET NULL là lưới an toàn: service xoá thẻ vẫn chủ động gỡ gán trước
-- (để đếm và báo số hội thoại bị ảnh hưởng), nhưng nếu user bị xoá cascade thì
-- không để lại tham chiếu chết.
ALTER TABLE conversation_members
    ADD COLUMN assigned_tag_id VARCHAR(40) NULL REFERENCES user_tags(id) ON DELETE SET NULL;

UPDATE conversation_members cm
SET assigned_tag_id = t.id
FROM user_tags t
WHERE t.user_id = cm.user_id
  AND t.name = cm.assigned_tag;

ALTER TABLE conversation_members
    DROP COLUMN assigned_tag;

CREATE INDEX idx_members_assigned_tag ON conversation_members (assigned_tag_id)
    WHERE assigned_tag_id IS NOT NULL;
