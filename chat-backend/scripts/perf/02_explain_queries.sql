-- ============================================================================
-- Đo hiệu năng ở TẦNG DB: chạy EXPLAIN (ANALYZE, BUFFERS) trên đúng các câu
-- keyset thật trong MessageRepositoryImpl để xác nhận 3 điều:
--   (1) PARTITION PRUNING: plan chỉ chạm partition của khoảng created_at,
--       KHÔNG "Append" toàn bộ 12+ partition.
--   (2) INDEX SCAN trên idx_messages_active (conversation_id, created_at DESC,
--       id DESC) WHERE deleted_at IS NULL — và KHÔNG có node "Sort".
--   (3) Latency ỔN ĐỊNH giữa trang đầu và trang sâu (offset 100k) — đặc tính
--       keyset, khác hẳn OFFSET.
--
-- CHẠY (cần psql để dùng \gset — hàm bơm biến từ query vào script):
--   docker exec -i app_chat_postgres psql -U chat -d chat < 02_explain_queries.sql
--
-- YÊU CẦU: đã chạy 01_seed_messages.sql (đã có ANALYZE messages).
-- ============================================================================

\timing on

-- Lấy 1 hội thoại nặng + 1 thành viên của nó vào biến :conv / :viewer
SELECT conversation_id AS conv, user_id AS viewer
FROM conversation_members
WHERE conversation_id LIKE 'c_perf_heavy_%'
ORDER BY conversation_id, user_id
LIMIT 1 \gset

\echo '>>> Hội thoại test:' :conv ' | viewer:' :viewer

-- ----------------------------------------------------------------------------
-- Q1 — Lịch sử TRANG ĐẦU (jdbcFindHistoryHead). Kỳ vọng: Index Scan Backward
--      trên idx_messages_active, KHÔNG Sort, chỉ chạm các partition có dữ liệu.
-- ----------------------------------------------------------------------------
\echo '=== Q1: history HEAD (trang đầu) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.* FROM messages m
WHERE m.conversation_id = :'conv'
  AND m.deleted_at IS NULL
  AND m.created_at > COALESCE(
      (SELECT cm.history_cleared_at FROM conversation_members cm
       WHERE cm.conversation_id = :'conv' AND cm.user_id = :'viewer'),
      '1970-01-01 00:00:00+00'::timestamptz)
  AND NOT EXISTS (
      SELECT 1 FROM user_message_hidden h
      WHERE h.user_id = :'viewer' AND h.message_id = m.id)
ORDER BY m.created_at DESC, m.id DESC
LIMIT 30;

-- ----------------------------------------------------------------------------
-- Lấy cursor ở SÂU trong lịch sử (bỏ qua 100k tin gần nhất) để test trang sâu.
-- ----------------------------------------------------------------------------
SELECT created_at AS cur_ts, id AS cur_id
FROM messages
WHERE conversation_id = :'conv' AND deleted_at IS NULL
ORDER BY created_at DESC, id DESC
OFFSET 100000 LIMIT 1 \gset

\echo '>>> Cursor sâu tại:' :'cur_ts' '/' :cur_id

-- ----------------------------------------------------------------------------
-- Q2 — Lịch sử TRANG SÂU (jdbcFindHistoryBefore) với cursor keyset ở offset 100k.
--      Kỳ vọng: latency ~ ngang Q1 (keyset không quét-rồi-bỏ 100k dòng như OFFSET).
--      QUAN TRỌNG: partition pruning phải loại các partition MỚI hơn cursor.
-- ----------------------------------------------------------------------------
\echo '=== Q2: history BEFORE (trang sâu, offset ~100k) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.* FROM messages m
WHERE m.conversation_id = :'conv'
  AND m.deleted_at IS NULL
  AND (m.created_at < :'cur_ts'
       OR (m.created_at = :'cur_ts' AND (cast(:'cur_id' as varchar) IS NULL OR m.id < :'cur_id')))
  AND m.created_at > COALESCE(
      (SELECT cm.history_cleared_at FROM conversation_members cm
       WHERE cm.conversation_id = :'conv' AND cm.user_id = :'viewer'),
      '1970-01-01 00:00:00+00'::timestamptz)
  AND NOT EXISTS (
      SELECT 1 FROM user_message_hidden h
      WHERE h.user_id = :'viewer' AND h.message_id = m.id)
ORDER BY m.created_at DESC, m.id DESC
LIMIT 30;

-- ----------------------------------------------------------------------------
-- Q3 — TÌM KIẾM full-text (GIN trigram idx_messages_text_trgm). Đây là điểm dễ
--      chậm nhất ở quy mô triệu dòng. "needle"/"NEEDLE" chỉ có ~0.1% số tin.
--      Xem plan có dùng Bitmap Index Scan trên idx_messages_text_trgm không, và
--      chi phí khi search TOÀN BỘ (không lọc conversation).
-- ----------------------------------------------------------------------------
\echo '=== Q3a: trigram search TRONG 1 hội thoại ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.* FROM messages m
WHERE m.conversation_id = :'conv'
  AND m.deleted_at IS NULL
  AND lower(m.text) LIKE '%needle%'
ORDER BY m.created_at DESC, m.id DESC
LIMIT 30;

\echo '=== Q3b: trigram search TOÀN HỆ THỐNG (cross-partition, không lọc hội thoại) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.* FROM messages m
WHERE m.deleted_at IS NULL
  AND lower(m.text) LIKE '%needle%'
ORDER BY m.created_at DESC, m.id DESC
LIMIT 30;

-- ----------------------------------------------------------------------------
-- Q4 — Tra cứu theo ID có prune partition (jdbcFindById dùng created_at ±30').
--      So sánh với tra id KHÔNG kèm created_at (quét mọi partition) để thấy giá
--      trị của việc decode timestamp từ ULID.
-- ----------------------------------------------------------------------------
SELECT id AS one_id, created_at AS one_ts
FROM messages WHERE conversation_id = :'conv' ORDER BY created_at DESC LIMIT 1 \gset

\echo '=== Q4a: findById CÓ prune (created_at BETWEEN ±30 phút) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.* FROM messages m
WHERE m.id = :'one_id'
  AND m.created_at >= (:'one_ts'::timestamptz - interval '30 minutes')
  AND m.created_at <= (:'one_ts'::timestamptz + interval '30 minutes')
LIMIT 1;

\echo '=== Q4b: findById KHÔNG prune (quét mọi partition — kịch bản xấu) ==='
EXPLAIN (ANALYZE, BUFFERS)
SELECT m.* FROM messages m WHERE m.id = :'one_id' LIMIT 1;

\timing off
