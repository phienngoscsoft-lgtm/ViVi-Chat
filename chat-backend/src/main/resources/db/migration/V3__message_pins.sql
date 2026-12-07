-- Tin nhắn được ghim trong một conversation. Pin là shared cho cả conversation
-- (giống Zalo): chỉ cần 1 row mỗi message, không có "pin theo từng user".
-- PK = message_id để đảm bảo 1 message chỉ có 1 row pin tại một thời điểm.

CREATE TABLE message_pins (
    message_id        varchar(40)  PRIMARY KEY REFERENCES messages(id) ON DELETE CASCADE,
    conversation_id   varchar(40)  NOT NULL    REFERENCES conversations(id) ON DELETE CASCADE,
    pinned_by         varchar(40)  NOT NULL    REFERENCES users(id),
    pinned_at         timestamptz  NOT NULL    DEFAULT now()
);

-- List pins của một conversation theo thứ tự mới-ghim-trước.
CREATE INDEX idx_message_pins_conv_pinned_at_desc
    ON message_pins (conversation_id, pinned_at DESC);
