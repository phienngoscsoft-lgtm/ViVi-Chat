-- ============================================================================
-- Seed dữ liệu hiệu năng: bơm hàng triệu tin nhắn vào bảng `messages` (đã
-- partition theo tháng) để đo hiệu năng đọc lịch sử ở quy mô lớn.
--
-- ĐẶC ĐIỂM QUAN TRỌNG (khớp schema thật):
--   * `messages` PARTITION BY RANGE(created_at) — script rải created_at ra CẢ
--     NĂM 2026 để phủ mọi partition tháng; nếu chỉ dồn 1 tháng thì kết quả đo
--     sẽ lạc quan giả (chỉ chạm 1 partition).
--   * `id` là ULID hợp lệ (prefix "m_", Crockford base32, phần thời gian encode
--     đúng created_at) → path `jdbcFindById` decode timestamp để prune partition
--     vẫn hoạt động đúng.
--   * Phân bố LỆCH thực tế: vài hội thoại "nặng" (mặc định 400k tin/hội thoại)
--     + nhiều hội thoại "nhẹ" — đây mới là kịch bản gây chậm thật.
--
-- CÁCH CHẠY (docker compose dev):
--   docker exec -i app_chat_postgres psql -U chat -d chat < 01_seed_messages.sql
--
-- DỌN DẸP sau khi test (mọi bản ghi seed đều có prefix _perf_):
--   xem cuối file.
--
-- TINH CHỈNH khối lượng: sửa các biến trong khối DO ở dưới.
-- ============================================================================

-- pg_trgm cần cho GIN trigram index trên text (đã bật ở migration search, giữ
-- đây cho chắc khi chạy trên DB mới).
CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- ----------------------------------------------------------------------------
-- Hàm sinh ULID test: prefix "m_" + 10 ký tự time (Crockford base32, encode
-- millis của `ts`) + 16 ký tự ngẫu nhiên. Khớp bảng chữ cái & cách decode trong
-- MessageRepositoryImpl.getInstantFromMessageId().
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION gen_test_ulid(ts timestamptz) RETURNS varchar AS $$
DECLARE
    alphabet text := '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
    ms       bigint := (extract(epoch from ts) * 1000)::bigint;
    result   text := '';
    i        int;
BEGIN
    -- 10 ký tự thời gian (50 bit, ms ~ 41 bit nên các bit cao là 0)
    FOR i IN REVERSE 9..0 LOOP
        result := result || substr(alphabet, ((ms >> (5 * i)) & 31)::int + 1, 1);
    END LOOP;
    -- 16 ký tự ngẫu nhiên (đủ chống trùng id trong seed)
    FOR i IN 1..16 LOOP
        result := result || substr(alphabet, (floor(random() * 32))::int + 1, 1);
    END LOOP;
    RETURN 'm_' || result;
END;
$$ LANGUAGE plpgsql VOLATILE;

-- ----------------------------------------------------------------------------
-- Seed users / conversations / members / messages.
-- Toàn bộ trong 1 transaction. Với 2M+ dòng có thể mất vài phút do phải bảo trì
-- GIN trigram index — xem README nếu muốn drop index trước để seed nhanh hơn.
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    -- >>> TINH CHỈNH KHỐI LƯỢNG Ở ĐÂY <<<
    user_count  int := 200;      -- số user test
    heavy_convs int := 5;        -- số hội thoại "nặng"
    heavy_count int := 400000;   -- tin nhắn / hội thoại nặng  (5 * 400k = 2.0M)
    light_convs int := 50;       -- số hội thoại "nhẹ"
    light_count int := 1000;     -- tin nhắn / hội thoại nhẹ   (50 * 1k = 50k)

    -- Khoảng thời gian rải tin nhắn — trải cả năm 2026 để phủ 12 partition tháng.
    span_start timestamptz := '2026-01-01 00:00:00+00';
    span_end   timestamptz := '2027-01-01 00:00:00+00';

    c        int;
    conv_id  varchar(40);
    user_a   varchar(40);
    user_b   varchar(40);
    n        int;
BEGIN
    -- 1) Users test
    INSERT INTO users (id, username, password_hash, display_name, created_at)
    SELECT 'u_perf_' || g,
           'perftest_' || g,
           '$2a$10$abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTU',  -- hash placeholder (không dùng để login)
           'Perf User ' || g,
           span_start
    FROM generate_series(1, user_count) g
    ON CONFLICT (id) DO NOTHING;

    -- 2) Hội thoại nặng + nhẹ (kiểu DM, 2 thành viên/hội thoại)
    FOR c IN 1 .. (heavy_convs + light_convs) LOOP
        IF c <= heavy_convs THEN
            conv_id := 'c_perf_heavy_' || c;
            n := heavy_count;
        ELSE
            conv_id := 'c_perf_light_' || (c - heavy_convs);
            n := light_count;
        END IF;

        -- Chọn 2 thành viên ngẫu nhiên khác nhau
        user_a := 'u_perf_' || (1 + floor(random() * user_count))::int;
        user_b := 'u_perf_' || (1 + floor(random() * user_count))::int;
        IF user_b = user_a THEN
            user_b := 'u_perf_' || (1 + ((floor(random() * user_count))::int + 1) % user_count);
        END IF;

        INSERT INTO conversations (id, type, dm_key, created_by, created_at)
        VALUES (conv_id, 'dm', conv_id || '_key', user_a, span_start)
        ON CONFLICT (id) DO NOTHING;

        INSERT INTO conversation_members (conversation_id, user_id, joined_at)
        VALUES (conv_id, user_a, span_start), (conv_id, user_b, span_start)
        ON CONFLICT (conversation_id, user_id) DO NOTHING;

        -- 3) Bơm tin nhắn: rải created_at đều trên [span_start, span_end)
        INSERT INTO messages (id, conversation_id, sender_id, content_type, text, created_at, has_url)
        SELECT
            gen_test_ulid(ts),
            conv_id,
            CASE WHEN random() < 0.5 THEN user_a ELSE user_b END,
            'text',
            'Perf message ' || g || ' @ ' || conv_id
                || CASE WHEN g % 1000 = 0 THEN ' NEEDLE dau-kim-hiem' ELSE '' END,  -- ~0.1% chứa "NEEDLE" để test trigram search
            ts,
            false
        FROM (
            SELECT g,
                   span_start + (g::float8 / n) * (span_end - span_start) AS ts
            FROM generate_series(1, n) g
        ) s;

        RAISE NOTICE 'Seeded % messages -> %', n, conv_id;
    END LOOP;

    RAISE NOTICE 'HOÀN TẤT: ~% tin nhắn tổng.', heavy_convs * heavy_count + light_convs * light_count;
END $$;

-- 4) Cập nhật thống kê cho planner (BẮT BUỘC trước khi EXPLAIN, nếu không plan sẽ sai)
ANALYZE messages;
ANALYZE conversation_members;

-- Kiểm tra nhanh phân bố theo partition:
SELECT count(*) AS total_messages FROM messages WHERE conversation_id LIKE 'c_perf_%';

-- ============================================================================
-- DỌN DẸP (chạy khi muốn xoá toàn bộ dữ liệu seed):
--
--   DELETE FROM messages            WHERE conversation_id LIKE 'c_perf_%';
--   DELETE FROM conversation_members WHERE conversation_id LIKE 'c_perf_%';
--   DELETE FROM conversations        WHERE id LIKE 'c_perf_%';
--   DELETE FROM users                WHERE id LIKE 'u_perf_%';
--   DROP FUNCTION IF EXISTS gen_test_ulid(timestamptz);
-- ============================================================================
