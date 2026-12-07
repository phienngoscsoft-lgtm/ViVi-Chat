-- V71 — Bỏ hai index trigram trên `messages` không còn truy vấn nào dùng.
--
-- V61 dựng chúng cho tìm kiếm tin nhắn/tệp bằng `search_normalize(col) LIKE …`. Rà
-- soát DB 2026-09-26 đo trên 3 triệu tin cho thấy chính kiểu khớp đó là thứ làm tìm
-- kiếm chậm: planner lấy danh sách ứng viên từ index trigram của CẢ HỆ THỐNG rồi mới
-- lọc theo người tìm — từ phổ biến mất 2,6s–18s. Tìm kiếm tin nhắn/tệp (toàn cục lẫn
-- trong hội thoại) nay khớp bằng `strpos(search_normalize(col), …) > 0` và đi theo
-- index (conversation_id, created_at): 1–3ms. `strpos` không index trigram nào trả lời
-- được, nên hai index này chỉ còn là chi phí:
--   * mỗi tin gửi đi phải tách trigram và ghi vào GIN — đo trên cùng máy: chèn 20.000
--     tin mất 490–626ms khi còn index, 170–220ms khi đã bỏ;
--   * 122MB (text) + ~4MB (tên tệp) trên dữ liệu dev 3 triệu tin, phình theo bảng.
--
-- Hàm search_normalize và các index trigram trên users / conversations / user_nicknames
-- vẫn giữ: tìm liên hệ và tên nhóm còn khớp bằng LIKE trên bảng nhỏ.
--
-- Không dùng DROP INDEX CONCURRENTLY: Postgres không hỗ trợ nó cho index trên bảng
-- partition. Bỏ index chỉ đụng catalog và xoá file nên khoá ghi rất ngắn.
--
-- Muốn dựng lại (chỉ khi quay về khớp bằng LIKE): chạy lại hai câu CREATE INDEX của
-- V61 — lưu ý chúng khoá ghi toàn bảng messages suốt lúc dựng, xem cảnh báo ở V61.

DROP INDEX IF EXISTS idx_messages_text_norm_trgm;
DROP INDEX IF EXISTS idx_messages_attachment_name_norm_trgm;
