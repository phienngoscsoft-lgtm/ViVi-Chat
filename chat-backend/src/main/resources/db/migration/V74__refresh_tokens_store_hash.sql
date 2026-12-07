-- V74 — Refresh token chỉ lưu dạng băm SHA-256, không lưu nguyên văn.
--
-- Trước đây refresh_tokens.token là chính chuỗi token client giữ. Ai đọc được DB hoặc
-- một file backup hằng ngày là cầm được phiên đăng nhập của mọi người suốt thời hạn
-- token (rà soát DB 2026-09-26). Giờ server chỉ giữ SHA-256 (hex) của token, băm
-- chuỗi client gửi lên rồi tra theo đó.
--
-- Không cần salt / hàm băm chậm: token là 128 bit ngẫu nhiên, không có từ điển nào để
-- dò ngược như mật khẩu.
--
-- Băm TẠI CHỖ các token đang có nên không ai bị đăng xuất: client vẫn gửi chuỗi cũ,
-- server băm ra đúng giá trị vừa ghi ở đây. Hex SHA-256 dài 64 ký tự, vừa khít
-- VARCHAR(64) sẵn có; token cũ dài 32 ký tự nên giá trị mới không bao giờ trùng giá
-- trị chưa băm trong lúc UPDATE chạy.

UPDATE refresh_tokens SET token = encode(sha256(convert_to(token, 'UTF8')), 'hex');

ALTER TABLE refresh_tokens RENAME COLUMN token TO token_hash;
