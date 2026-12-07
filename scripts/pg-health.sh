#!/usr/bin/env bash
# Cảnh báo khi Postgres bắt đầu xuống sức — chạy bằng cron, không phải đợi người dùng
# than "app dạo này chậm".
#
# Kiểu hỏng mà script này săn không tạo ra lỗi nào: bảng phình dòng chết, thống kê cũ,
# một transaction bị bỏ quên chặn cả autovacuum. Mọi truy vấn vẫn trả đúng kết quả, chỉ
# chậm dần đều — nên nó không lọt vào log lỗi, không bật báo động, và tới lúc thấy được
# thì đã tích lại vài tháng. Bốn phép đo dưới đây là những chỉ dấu xuất hiện SỚM.
#
# Dùng:
#   ./scripts/pg-health.sh          # im lặng khi ổn — dạng dùng cho cron
#   ./scripts/pg-health.sh -v       # in toàn bộ số đo kể cả khi bình thường
#   ./scripts/pg-health.sh --deep   # thêm phép đếm dòng mồ côi (quét bảng, chạy tay)
#
# Cron hàng ngày. Phải ghi ra file log: cron không có nơi nào khác để đổ output, và máy
# chủ không cài trình gửi thư thì nó vứt đi.
#   30 7 * * *  cd /opt/app-chat && ./scripts/pg-health.sh >> /var/log/chat-pg-health.log 2>&1
#
# Ngưỡng đặt qua .env:
#   PG_DEAD_TUPLE_WARN_PERCENT=20    # tỉ lệ dòng chết bắt đầu đáng lo
#   PG_DEAD_TUPLE_CRIT_PERCENT=40    # tỉ lệ dòng chết phải xử lý trong ngày
#   PG_LONG_TXN_MINUTES=15           # transaction sống lâu hơn mức này là chặn vacuum
# Nơi nhận cảnh báo (email, webhook) cấu hình chung cho mọi script — xem send-alert.sh.
#
# Mã thoát: 0 = bình thường, 1 = có cảnh báo, 2 = có mục nguy cấp.
set -euo pipefail

VERBOSE=0
DEEP=0
for arg in "$@"; do
    case "$arg" in
        -v|--verbose) VERBOSE=1 ;;
        --deep) DEEP=1 ;;
        *) echo "Tham số không hiểu: $arg" >&2; exit 64 ;;
    esac
done

# Đọc .env mà KHÔNG `source` nó: các giá trị cron trong đó không đặt trong nháy
# (APP_AVATAR_GC_CRON=0 0 * * * *), shell sẽ hiểu là lệnh `0` và giết cả script.
read_env() {
    local key="$1"
    [ -f .env ] || return 0
    sed -n "s/^[[:space:]]*${key}=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

DEAD_WARN="${PG_DEAD_TUPLE_WARN_PERCENT:-$(read_env PG_DEAD_TUPLE_WARN_PERCENT)}"; : "${DEAD_WARN:=20}"
DEAD_CRIT="${PG_DEAD_TUPLE_CRIT_PERCENT:-$(read_env PG_DEAD_TUPLE_CRIT_PERCENT)}"; : "${DEAD_CRIT:=40}"
LONG_TXN_MINUTES="${PG_LONG_TXN_MINUTES:-$(read_env PG_LONG_TXN_MINUTES)}"; : "${LONG_TXN_MINUTES:=15}"

PG_CONTAINER="${PG_CONTAINER:-app_chat_postgres_prod}"
PG_USER="$(read_env POSTGRES_USER)"; : "${PG_USER:=chat}"
PG_DB="$(read_env POSTGRES_DB)"; : "${PG_DB:=chat}"

# Bảng nhỏ luôn dao động quanh tỉ lệ dòng chết cao mà chẳng hại gì (một bảng 10 dòng có
# 5 dòng chết là 50%). Chỉ xét bảng đã đủ lớn để tỉ lệ nói lên điều gì đó.
MIN_DEAD_TUPLES=10000

# -qtAX: không tiêu đề, không căn cột, không đọc ~/.psqlrc — output để máy đọc.
psql_query() {
    docker exec -i "${PG_CONTAINER}" psql -U "${PG_USER}" -d "${PG_DB}" -qtAX -F'|' -c "$1"
}

if ! docker inspect "${PG_CONTAINER}" >/dev/null 2>&1; then
    echo "Không tìm thấy container ${PG_CONTAINER}. Đặt PG_CONTAINER=<tên> nếu khác." >&2
    exit 64
fi

warnings=()
criticals=()
report=()

# ---------------------------------------------------------------------------
# 1. Dòng chết tích lại — dấu hiệu autovacuum không đuổi kịp nhịp ghi.
# ---------------------------------------------------------------------------
while IFS='|' read -r table_name dead_tuples dead_percent last_vacuum; do
    [ -n "${table_name}" ] || continue
    report+=("  ${table_name}: ${dead_tuples} dòng chết (${dead_percent}%), autovacuum gần nhất: ${last_vacuum:-chưa bao giờ}")

    if [ "${dead_percent%.*}" -ge "${DEAD_CRIT}" ]; then
        criticals+=("${table_name} có ${dead_percent}% dòng chết (${dead_tuples} dòng)")
    elif [ "${dead_percent%.*}" -ge "${DEAD_WARN}" ]; then
        warnings+=("${table_name} có ${dead_percent}% dòng chết (${dead_tuples} dòng)")
    fi
done < <(psql_query "
    SELECT relname,
           n_dead_tup,
           round(100.0 * n_dead_tup / GREATEST(n_live_tup, 1), 1),
           COALESCE(to_char(GREATEST(last_autovacuum, last_vacuum), 'YYYY-MM-DD HH24:MI'), '')
      FROM pg_stat_user_tables
     WHERE n_dead_tup > ${MIN_DEAD_TUPLES}
     ORDER BY n_dead_tup DESC
     LIMIT 10;")

# ---------------------------------------------------------------------------
# 2. Thứ CHẶN vacuum. Đây là phần quan trọng nhất và cũng dễ bị bỏ sót nhất: vacuum
#    không được phép dọn dòng chết mới hơn transaction cũ nhất còn sống. Một phiên psql
#    quên đóng hay một replication slot chết giữ nguyên mốc đó, và mọi tuning ngưỡng ở
#    trên trở thành vô nghĩa — autovacuum vẫn chạy, vẫn báo thành công, mà không dọn
#    được gì.
# ---------------------------------------------------------------------------
blocker_count="$(psql_query "
    SELECT count(*)
      FROM pg_stat_activity
     WHERE state IN ('idle in transaction', 'active')
       AND xact_start IS NOT NULL
       AND now() - xact_start > interval '${LONG_TXN_MINUTES} minutes'
       AND pid <> pg_backend_pid();")"

if [ "${blocker_count}" -gt 0 ]; then
    criticals+=("${blocker_count} transaction sống quá ${LONG_TXN_MINUTES} phút — đang chặn vacuum dọn dòng chết")
    while IFS='|' read -r pid duration state query_head; do
        [ -n "${pid}" ] || continue
        report+=("  pid ${pid} (${state}, ${duration}): ${query_head}")
    done < <(psql_query "
        SELECT pid,
               state,
               date_trunc('second', now() - xact_start),
               left(regexp_replace(query, '\s+', ' ', 'g'), 80)
          FROM pg_stat_activity
         WHERE state IN ('idle in transaction', 'active')
           AND xact_start IS NOT NULL
           AND now() - xact_start > interval '${LONG_TXN_MINUTES} minutes'
           AND pid <> pg_backend_pid();")
fi

inactive_slots="$(psql_query "SELECT count(*) FROM pg_replication_slots WHERE NOT active;" 2>/dev/null || echo 0)"
if [ "${inactive_slots}" -gt 0 ]; then
    criticals+=("${inactive_slots} replication slot không hoạt động — giữ WAL và chặn vacuum vô thời hạn")
fi

prepared_txns="$(psql_query "SELECT count(*) FROM pg_prepared_xacts;" 2>/dev/null || echo 0)"
if [ "${prepared_txns}" -gt 0 ]; then
    criticals+=("${prepared_txns} prepared transaction bị bỏ quên — chặn vacuum như trên")
fi

# ---------------------------------------------------------------------------
# 3. Tuổi transaction ID. Mốc 200 triệu là lúc Postgres tự khởi động vacuum chống
#    wraparound (không hỏi ý ai, không nhường I/O). Thấy trước mốc đó thì còn chọn được
#    giờ để dọn; để nó tự chạy giữa giờ cao điểm thì không.
# ---------------------------------------------------------------------------
# relkind 'p' (bảng cha phân vùng) không có storage nên relfrozenxid = 0, và age(0) trả
# về 2^31-1 — lấy cả nó vào thì phép đo lúc nào cũng kêu nguy cấp. Chỉ bảng thật mới có
# mốc đóng băng để mà đo.
max_xid_age="$(psql_query "
    SELECT COALESCE(max(age(relfrozenxid)), 0)
      FROM pg_class
     WHERE relkind IN ('r', 'm')
       AND relfrozenxid <> 0;")"
report+=("  Tuổi transaction ID lớn nhất: ${max_xid_age} (mốc tự dọn: 200000000)")
if [ "${max_xid_age}" -gt 150000000 ]; then
    warnings+=("tuổi transaction ID đã tới ${max_xid_age} — sắp chạm vacuum chống wraparound")
fi

# ---------------------------------------------------------------------------
# 4. Quy mô bảng phân vùng. Không phải cảnh báo mà là số để so giữa các tháng: số phân
#    vùng chỉ tăng (chưa có cơ chế gỡ phân vùng cũ), và mỗi lần mở hội thoại phải chạm
#    index của mọi phân vùng vì truy vấn lịch sử không chặn khoảng thời gian.
# ---------------------------------------------------------------------------
while IFS='|' read -r partition_count total_size index_size; do
    [ -n "${partition_count}" ] || continue
    report+=("  messages: ${partition_count} phân vùng, dữ liệu ${total_size}, riêng index ${index_size}")
# pg_total_relation_size('messages') trả 0: bảng CHA phân vùng không giữ dữ liệu nào cả.
# Kích thước thật nằm ở các phân vùng lá, phải cộng qua pg_partition_tree.
done < <(psql_query "
    SELECT count(*),
           pg_size_pretty(COALESCE(sum(pg_total_relation_size(relid)), 0)),
           pg_size_pretty(COALESCE(sum(pg_indexes_size(relid)), 0))
      FROM pg_partition_tree('messages')
     WHERE isleaf;")

# ---------------------------------------------------------------------------
# 4b. messages_default phải luôn rỗng. Có dòng nghĩa là có tháng thiếu phân vùng — và
#     Postgres sẽ TỪ CHỐI tạo phân vùng cho tháng đó cho tới khi dời tin ra, nên tin cứ
#     dồn tiếp vào default. Backend chỉ ghi ERROR vào log; đây là lối báo ra ngoài.
# ---------------------------------------------------------------------------
default_partition_rows="$(psql_query "SELECT count(*) FROM messages_default;")"
if [ "${default_partition_rows}" -gt 0 ]; then
    criticals+=("messages_default đang giữ ${default_partition_rows} tin — thiếu phân vùng tháng; xử lý theo deploy-runbook-onprem.md mục \"Tin nhắn rơi vào messages_default\"")
fi

# ---------------------------------------------------------------------------
# 5. Dòng mồ côi (chỉ với --deep). V27 gỡ khoá ngoại vật lý trỏ tới messages để phân
#    vùng được, nên việc dọn dữ liệu con giờ nằm ở tầng ứng dụng (MessagePurgeService).
#    Mọi đường xoá tin nhắn KHÔNG đi qua đó đều để lại rác lặng lẽ. Quét bảng nên đắt —
#    không đưa vào cron hàng ngày.
# ---------------------------------------------------------------------------
if [ "${DEEP}" -eq 1 ]; then
    while IFS='|' read -r child_table orphan_count; do
        [ -n "${child_table}" ] || continue
        report+=("  ${child_table}: ${orphan_count} dòng mồ côi")
        [ "${orphan_count}" -gt 0 ] && warnings+=("${child_table} còn ${orphan_count} dòng trỏ tới tin nhắn không còn tồn tại")
    done < <(psql_query "
        SELECT 'message_reactions', count(*) FROM message_reactions r
          WHERE NOT EXISTS (SELECT 1 FROM messages m WHERE m.id = r.message_id)
        UNION ALL
        SELECT 'user_message_hidden', count(*) FROM user_message_hidden h
          WHERE NOT EXISTS (SELECT 1 FROM messages m WHERE m.id = h.message_id)
        UNION ALL
        SELECT 'message_bookmarks', count(*) FROM message_bookmarks b
          WHERE NOT EXISTS (SELECT 1 FROM messages m WHERE m.id = b.message_id)
        UNION ALL
        SELECT 'message_pins', count(*) FROM message_pins p
          WHERE NOT EXISTS (SELECT 1 FROM messages m WHERE m.id = p.message_id);")
fi

# ---------------------------------------------------------------------------
# Kết luận
# ---------------------------------------------------------------------------
# Hướng xử lý in kèm cảnh báo: người trực lúc 2h sáng không nên phải đi tìm tài liệu.
remedies() {
    echo "Xử lý, theo thứ tự:"
    echo "  1. Có transaction/slot bị treo? Gỡ TRƯỚC — mọi thứ khác vô ích khi vacuum bị chặn:"
    echo "     docker exec -it ${PG_CONTAINER} psql -U ${PG_USER} -d ${PG_DB} -c \"SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE state='idle in transaction' AND now()-xact_start > interval '1 hour';\""
    echo "  2. Dọn ngay bảng đang phình (chạy được lúc hệ thống đang chạy):"
    echo "     docker exec -it ${PG_CONTAINER} psql -U ${PG_USER} -d ${PG_DB} -c 'VACUUM (ANALYZE) <tên_bảng>;'"
    echo "  3. Lặp lại hàng tuần ở cùng một bảng? Hạ ngưỡng riêng của bảng đó —"
    echo "     xem migration V60__autovacuum_tuning_hot_tables.sql, rồi nâng"
    echo "     PG_AUTOVACUUM_COST_LIMIT trong .env và chạy: docker compose up -d postgres"
    echo "  4. Index phình dù dòng chết đã dọn: REINDEX INDEX CONCURRENTLY <tên_index>;"
    echo "     (cần chỗ trống đĩa bằng kích thước index — kiểm tra bằng check-disk-space.sh)"
}

# Toàn bộ những gì người xử lý cần, trong một khối: mọi mục vượt ngưỡng (tiêu đề thư chỉ
# chứa được mục đầu), số đo để đối chiếu, rồi hướng xử lý.
alert_body() {
    if [ "${#criticals[@]}" -gt 0 ]; then
        echo "NGUY CẤP:"
        printf '  - %s\n' "${criticals[@]}"
    fi
    if [ "${#warnings[@]}" -gt 0 ]; then
        echo "CẢNH BÁO:"
        printf '  - %s\n' "${warnings[@]}"
    fi
    echo
    echo "Số đo — ${PG_DB} @ ${PG_CONTAINER}:"
    printf '%s\n' "${report[@]}"
    echo
    remedies
}

# Ghi vào log và gửi đi CÙNG một nội dung: người nhận thư thường không phải người vào được
# máy để đọc log. Gửi qua send-alert.sh để mọi cảnh báo đi chung một bộ kênh (email,
# webhook). Gửi lỗi hay chưa cấu hình kênh nào không được đổi mã thoát của script này —
# cron và các script gọi nó dựa vào mã đó.
alert() {
    local title="$1" body other_count
    other_count=$(( ${#criticals[@]} + ${#warnings[@]} - 1 ))
    [ "$other_count" -eq 0 ] || title="${title} (và ${other_count} mục khác)"
    body="$(alert_body)"
    echo "$(date '+%Y-%m-%d %H:%M:%S') ${title}" >&2
    printf '%s\n' "$body" >&2
    "$(dirname "$0")/send-alert.sh" "$title" "$body" || true
}

if [ "${#criticals[@]}" -gt 0 ]; then
    alert "Postgres NGUY CẤP — ${criticals[0]}"
    exit 2
fi

if [ "${#warnings[@]}" -gt 0 ]; then
    alert "Postgres cảnh báo — ${warnings[0]}"
    exit 1
fi

if [ "${VERBOSE}" -eq 1 ]; then
    echo "Sức khoẻ Postgres — ${PG_DB} @ ${PG_CONTAINER}"
    printf '%s\n' "${report[@]}"
    echo "Không có mục nào vượt ngưỡng."
fi
exit 0
