# Test hiệu năng tin nhắn ở quy mô hàng triệu dòng

Bộ script đo hiệu năng đọc lịch sử tin nhắn khi bảng `messages` chứa hàng triệu
bản ghi. Thiết kế bám sát schema thật: bảng `messages` **partition theo tháng**
(`PARTITION BY RANGE(created_at)`), **keyset pagination** `(created_at DESC, id DESC)`,
index `idx_messages_active`.

## 3 tầng test

| Tầng | Mục tiêu | Công cụ |
|------|----------|---------|
| 1. Seed | Bơm hàng triệu tin nhắn phân bố lệch thực tế | `01_seed_messages.sql` |
| 2. Query (DB) | `EXPLAIN ANALYZE` — xác nhận pruning + index scan, không Sort | `02_explain_queries.sql` |
| 3. Load (API/realtime) | Concurrency lên endpoint lịch sử + Centrifugo fanout | k6 / Gatling (xem cuối) |

Làm **tầng 1 + 2 trước** — rẻ, nhanh, và thường đủ lộ điểm nghẽn (HikariCP pool
= 10, hoặc trigram search) trước khi cần load test đầy đủ.

## Chạy

Postgres dev chạy qua docker compose (`make up`), container `app_chat_postgres`,
db `chat`, user `chat`.

```bash
cd chat-backend/scripts/perf

# Tầng 1 — seed (mặc định ~2.05M tin: 5 hội thoại nặng 400k + 50 nhẹ 1k).
# Có thể mất vài phút do bảo trì GIN trigram index.
docker exec -i app_chat_postgres psql -U chat -d chat < 01_seed_messages.sql

# Tầng 2 — EXPLAIN ANALYZE (cần psql cho \gset, đọc file qua stdin):
docker exec -i app_chat_postgres psql -U chat -d chat < 02_explain_queries.sql
```

Tinh chỉnh khối lượng: sửa các biến đầu khối `DO $$` trong `01_seed_messages.sql`
(`heavy_count`, `heavy_convs`, ...). Muốn 10M tin: đặt `heavy_count := 2000000`.

## Đọc kết quả EXPLAIN — cần nhìn gì

Với **Q1 (head)** và **Q2 (trang sâu, offset ~100k)**, plan ĐẠT khi:

- ✅ `Index Scan Backward using idx_messages_active` (hoặc `..._conversation_created_desc`).
- ✅ **KHÔNG có node `Sort`** — nếu xuất hiện `Sort` nghĩa là index chưa khớp
  thứ tự `(created_at DESC, id DESC)` (đây là lý do migration V38 thêm `id DESC`).
- ✅ Chỉ `Append` vài partition, không phải toàn bộ 12+ (partition pruning).
- ✅ `Execution Time` của Q2 **xấp xỉ** Q1 — keyset không quét-rồi-bỏ 100k dòng
  như `OFFSET` cổ điển. Nếu Q2 chậm hơn Q1 nhiều lần → cursor/index có vấn đề.

Với **Q3 (trigram search)**: kỳ vọng `Bitmap Index Scan on idx_messages_text_trgm`.
`Q3b` (search toàn hệ thống, không lọc hội thoại) là kịch bản đắt nhất — nếu chậm,
đây là ứng viên số 1 cần tối ưu (giới hạn theo hội thoại / khoảng thời gian, hoặc
chuyển sang full-text search chuyên dụng).

## Dọn dẹp

Mọi bản ghi seed có prefix `_perf_`:

```sql
DELETE FROM messages            WHERE conversation_id LIKE 'c_perf_%';
DELETE FROM conversation_members WHERE conversation_id LIKE 'c_perf_%';
DELETE FROM conversations        WHERE id LIKE 'c_perf_%';
DELETE FROM users                WHERE id LIKE 'u_perf_%';
DROP FUNCTION IF EXISTS gen_test_ulid(timestamptz);
```

## Tầng 3 — Load test đồng thời (`03_load_test.mjs`)

Node thuần (không cần cài k6). Tự ký JWT HS256 (tự dò `app.jwt.secret`, không in
ra), mô phỏng user mở hội thoại DM 400k tin rồi cuộn 3 trang, tăng dần VU.

```bash
# Cần 2 user + hội thoại DM 400k tin đã seed (xem lệnh dưới cùng README).
node chat-backend/scripts/perf/03_load_test.mjs
```

Chuẩn bị dữ liệu cho tầng 3 (chỉ chạy 1 lần):

```sql
-- 2 user test + hội thoại DM khớp ChannelNames.dmKey(A,B) = "u_perfloadA_u_perfloadB"
INSERT INTO users (id, username, password_hash, display_name, created_at) VALUES
  ('u_perfloadA','perfload_alice','$2a$10$abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTU','Perf Alice','2026-01-01+00'),
  ('u_perfloadB','perfload_bob',  '$2a$10$abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTU','Perf Bob',  '2026-01-01+00')
ON CONFLICT (id) DO NOTHING;
INSERT INTO conversations (id, type, dm_key, created_by, created_at)
VALUES ('c_perf_dm_load','dm','u_perfloadA_u_perfloadB','u_perfloadA','2026-01-01+00') ON CONFLICT DO NOTHING;
INSERT INTO conversation_members (conversation_id, user_id, joined_at) VALUES
  ('c_perf_dm_load','u_perfloadA','2026-01-01+00'),('c_perf_dm_load','u_perfloadB','2026-01-01+00') ON CONFLICT DO NOTHING;
INSERT INTO messages (id, conversation_id, sender_id, content_type, text, created_at, has_url)
SELECT gen_test_ulid(ts), 'c_perf_dm_load',
       CASE WHEN random()<0.5 THEN 'u_perfloadA' ELSE 'u_perfloadB' END, 'text', 'DM load message '||g, ts, false
FROM (SELECT g, timestamptz '2026-01-01+00' + (g::float8/400000)*(timestamptz '2027-01-01+00' - timestamptz '2026-01-01+00') AS ts
      FROM generate_series(1,400000) g) s;
ANALYZE messages;
```

### Đọc kết quả — dấu hiệu bão hoà HikariCP pool = 10

Kết quả mẫu (máy dev, 2.05M tin, hội thoại 400k):

```
Stage         VU   Reqs   RPS   p50   p95   p99   max   errors
baseline (1)    1   1506   301   3.1   4.1   6.7  38.4   0
10 VU          10  15834  1581   5.9   9.2  11.9  33.2   0
50 VU          50  16386  1628  29.2  50.0  61.8 149.9   0
100 VU        100  16446  1623  59.6 105.7 123.0 250.9   0
200 VU        200  16299  1588 122.9 185.2 252.4 479.9   0
```

- **Throughput bão hoà ~1600 RPS từ ~10 VU trở đi** — thêm VU KHÔNG tăng RPS,
  chỉ tăng latency tuyến tính. Đây là chữ ký của giới hạn pool: định luật Little
  `latency ≈ VU / throughput` (200/1588 ≈ 126ms ≈ p50 quan sát).
- **0 lỗi tới 200 VU** — request xếp hàng chờ connection (Tomcat queue), không
  timeout/drop. Hệ thống suy giảm "mềm", không sập.
- Query đơn ~1ms (tầng 2) nhưng mỗi request history còn kèm reactions / bookmarks
  / pin-events / parent-lookup → chi phí thực ~6ms/req giữ 1 connection.

### Nếu cần throughput cao hơn

1. **Tăng `spring.datasource.hikari.maximum-pool-size`** (10 → 20–30), cân với
   `max_connections` của Postgres và số core. Đây là đòn bẩy trực tiếp nhất.
2. **Giảm query phụ mỗi request** (N+1 reactions/bookmarks/pin) — gộp hoặc cache.
3. **Cache trang đầu mỗi hội thoại** (chưa có Redis/Caffeine) — chỉ làm SAU khi
   (1)(2) chưa đủ; cache che vấn đề chứ không sửa query chậm.

**Centrifugo fanout** (số subscriber/kênh realtime) là đường độc lập với DB pool,
cần test riêng — chưa nằm trong script này.
