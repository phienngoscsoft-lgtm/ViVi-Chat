-- V32 — Thêm index cho khóa ngoại trên bảng meetings, tasks và meeting_participants

CREATE INDEX idx_meetings_conversation_id ON meetings(conversation_id);
CREATE INDEX idx_tasks_conversation_id ON tasks(conversation_id);
CREATE INDEX idx_tasks_creator_id ON tasks(creator_id);
CREATE INDEX idx_meeting_participants_user_id ON meeting_participants(user_id);
