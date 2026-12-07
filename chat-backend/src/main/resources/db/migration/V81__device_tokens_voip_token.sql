-- V81 — Token PushKit (VoIP) của iPhone.
--
-- iOS chỉ đánh thức một app đã tắt để đổ chuông cuộc gọi khi push đi qua kênh VoIP của
-- APNs, mà kênh đó dùng một token RIÊNG, khác token FCM đang lưu ở cột `token`. Token
-- VoIP được lưu ngay trên dòng của chính máy đó thay vì thành một dòng riêng, để mọi
-- đường gỡ máy sẵn có (đăng xuất, đá phiên, khoá tài khoản, GC token nguội) tự gỡ luôn
-- khả năng đổ chuông — không phải nhớ dọn ở hai nơi.
--
-- NULL = máy không phải iPhone, hoặc iPhone chạy bản app chưa đăng ký PushKit.

ALTER TABLE device_tokens ADD COLUMN IF NOT EXISTS voip_token varchar(200);

COMMENT ON COLUMN device_tokens.voip_token IS
    'Token PushKit (VoIP) của iPhone, dạng hex. NULL = máy không nhận push VoIP.';

-- Hai truy vấn dùng tới cột này đều tra theo chính giá trị token: gỡ token khỏi máy cũ
-- khi một máy khác đăng ký nó, và gỡ token mà APNs báo đã chết.
CREATE INDEX IF NOT EXISTS idx_device_tokens_voip_token
    ON device_tokens (voip_token) WHERE voip_token IS NOT NULL;
