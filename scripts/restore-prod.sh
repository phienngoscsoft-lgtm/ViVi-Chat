#!/usr/bin/env bash
# Khôi phục dữ liệu từ bản backup của backup-prod.sh.
#
# Đưa cho script một gói backup — nó tự lo phần còn lại. Không cần đứng đúng thư mục,
# không cần .env có sẵn: cấu hình (tên DB, user, bucket) nằm ngay trong gói backup nên
# script đọc từ đó khi máy chưa có gì. Đây là điểm mấu chốt cho kịch bản tệ nhất —
# mất cả VPS, dựng máy mới trắng, trong tay chỉ có một file backup.
#
# Dùng:
#   ./restore-prod.sh                          # diễn tập bản mới nhất trong ./backups
#   ./restore-prod.sh full_20260823-064441.tar # diễn tập từ gói mang đi
#   ./restore-prod.sh /media/usb/backups       # diễn tập từ thư mục backup bất kỳ
#   ./restore-prod.sh --list                   # xem có những bản nào
#
#   ./restore-prod.sh full_20260823-064441.tar --apply   # KHÔI PHỤC THẬT
#   ./restore-prod.sh full_20260823-064441.tar --apply --with-config
#
# Cờ:
#   (không có)      Diễn tập: nạp vào database + bucket tạm, đối chiếu, rồi tự dọn.
#                   Không chạm dữ liệu thật. An toàn để chạy trên máy đang phục vụ.
#   --apply         Khôi phục thật, ghi đè database và bucket. Hỏi xác nhận.
#   --with-config   Kèm --apply: bung cả .env / license.key / compose ra thư mục hiện
#                   tại. Chỉ dùng khi dựng máy mới; trên máy đang chạy thì đừng.
#   --list          Liệt kê các bản backup tìm thấy.
#
# Chạy bằng sudo nếu user không thuộc nhóm docker.
set -euo pipefail

MODE="drill"
WITH_CONFIG=0
SOURCE=""

for arg in "$@"; do
  case "$arg" in
    --apply)       MODE="apply" ;;
    --drill)       MODE="drill" ;;
    --list)        MODE="list" ;;
    --with-config) WITH_CONFIG=1 ;;
    -h|--help)     sed -n '2,30p' "$0"; exit 0 ;;
    *)             SOURCE="$arg" ;;
  esac
done

die() { echo "LỖI: $*" >&2; exit 1; }
say() { echo "$*"; }

# Thư mục tạm dùng chung cho mọi thứ phải bung ra: gói .tar, .env lấy từ gói cấu hình.
# Dọn khi thoát dù thành công hay lỗi — restore để lại rác trên máy đang sự cố là tệ.
TMP_DIR="$(mktemp -d)"
cleanup_tmp() { rm -rf "$TMP_DIR"; }
trap cleanup_tmp EXIT

# ------------------------------------------------------ 1. Tìm nguồn backup

# Trả về thư mục chứa pg_<TS>.sql.gz / config_<TS>.tar.gz / minio_<TS>/.
# Nguồn có thể là gói .tar mang đi, một thư mục backup, hay không gì cả.
resolve_source() {
  local src="$1"

  if [ -z "$src" ]; then
    for candidate in ./backups /opt/app-chat/backups .; do
      if compgen -G "$candidate/pg_*.sql.gz" >/dev/null 2>&1; then echo "$candidate"; return; fi
    done
    die "không tìm thấy backup nào. Chỉ đường dẫn tới file full_*.tar hoặc thư mục backups."
  fi

  if [ -d "$src" ]; then echo "$src"; return; fi

  if [ -f "$src" ]; then
    case "$src" in
      *.tar|*.tar.gz|*.tgz)
        say "==> Bung gói $src..." >&2
        tar -xf "$src" -C "$TMP_DIR"
        echo "$TMP_DIR"
        return ;;
      *) die "không nhận ra định dạng '$src'. Cần file full_*.tar hoặc thư mục backups." ;;
    esac
  fi

  die "không thấy '$src'."
}

SRC_DIR="$(resolve_source "$SOURCE")"

list_timestamps() {
  find "$SRC_DIR" -maxdepth 1 -name 'pg_*.sql.gz' \
    | sed -e 's|.*/pg_||' -e 's|\.sql\.gz$||' | sort
}

if [ "$MODE" = "list" ]; then
  say "Các bản backup trong $SRC_DIR:"
  list_timestamps | while read -r ts; do
    [ -n "$ts" ] || continue
    size="$(du -h "$SRC_DIR/pg_${ts}.sql.gz" | cut -f1)"
    minio_mark="$([ -d "$SRC_DIR/minio_${ts}" ] && echo 'minio ✓' || echo 'minio ✗')"
    cfg_mark="$([ -f "$SRC_DIR/config_${ts}.tar.gz" ] && echo 'config ✓' || echo 'config ✗')"
    say "  $ts   pg $size   $minio_mark   $cfg_mark"
  done
  exit 0
fi

TS="$(list_timestamps | tail -n1)"
[ -n "$TS" ] || die "không có bản backup nào trong $SRC_DIR."

PG_DUMP_FILE="$SRC_DIR/pg_${TS}.sql.gz"
CONFIG_FILE="$SRC_DIR/config_${TS}.tar.gz"
MINIO_SNAPSHOT="$(cd "$SRC_DIR" && pwd)/minio_${TS}"
[ -d "$MINIO_SNAPSHOT" ] || die "thiếu snapshot kho tệp $MINIO_SNAPSHOT."

# ------------------------------------------------------ 2. Lấy cấu hình

# Ưu tiên .env của máy đang chạy; không có thì moi .env ra từ chính gói backup. Nhờ vậy
# script chạy được trên máy mới dựng, nơi chưa có gì ngoài file backup vừa chép sang.
ENV_FILE=""
if [ -f .env ]; then
  ENV_FILE=".env"
  say "==> Cấu hình: .env của máy này"
elif [ -f "$CONFIG_FILE" ] && tar -xzf "$CONFIG_FILE" -C "$TMP_DIR" .env 2>/dev/null; then
  ENV_FILE="$TMP_DIR/.env"
  say "==> Cấu hình: lấy từ gói backup (máy này chưa có .env)"
else
  die "không tìm thấy cấu hình. Cần .env ở thư mục hiện tại, hoặc $CONFIG_FILE có chứa .env."
fi

# Không `source` .env: giá trị cron trong đó không đặt trong nháy
# (APP_AVATAR_GC_CRON=0 0 * * * *) nên shell hiểu là lệnh `0` và giết cả script.
read_env() {
  sed -n "s/^[[:space:]]*$1=//p" "$ENV_FILE" | tail -n1 \
    | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

POSTGRES_USER="$(read_env POSTGRES_USER)"; : "${POSTGRES_USER:=chat}"
POSTGRES_DB="$(read_env POSTGRES_DB)"; : "${POSTGRES_DB:=chat}"
MINIO_ROOT_USER="$(read_env MINIO_ROOT_USER)"; : "${MINIO_ROOT_USER:=minioadmin}"
MINIO_ROOT_PASSWORD="$(read_env MINIO_ROOT_PASSWORD)"; : "${MINIO_ROOT_PASSWORD:=minioadmin}"
MINIO_BUCKET="$(read_env MINIO_BUCKET)"; : "${MINIO_BUCKET:=chat-attachments}"
APP_AVATAR_BUCKET="$(read_env APP_AVATAR_BUCKET)"; : "${APP_AVATAR_BUCKET:=avatars}"

# Tên container/mạng: lấy từ .env nếu có, không thì tự dò từ Docker. Tự dò để máy mới
# dựng bằng tên project khác vẫn chạy được mà không phải sửa gì.
detect_container() {
  docker ps --format '{{.Names}}' | grep -m1 "$1" || true
}
PG_CONTAINER="$(read_env PG_CONTAINER)"; : "${PG_CONTAINER:=$(detect_container postgres)}"
BACKEND_CONTAINER="$(read_env BACKEND_CONTAINER)"; : "${BACKEND_CONTAINER:=$(detect_container backend)}"
MINIO_CONTAINER="$(detect_container minio)"
[ -n "$PG_CONTAINER" ] || die "không thấy container Postgres nào đang chạy. Bật hệ thống lên trước: docker compose up -d"

MINIO_NETWORK="$(read_env MINIO_NETWORK)"
if [ -z "$MINIO_NETWORK" ] && [ -n "$MINIO_CONTAINER" ]; then
  MINIO_NETWORK="$(docker inspect "$MINIO_CONTAINER" \
    --format '{{range $name, $_ := .NetworkSettings.Networks}}{{$name}}{{break}}{{end}}')"
fi
: "${MINIO_NETWORK:=app-chat_default}"

# ------------------------------------------------------ 3. Tiện ích Docker

psql_run() { docker exec -i "$PG_CONTAINER" psql -U "$POSTGRES_USER" "$@"; }
# -tA cho mọi truy vấn script đọc: thiếu nó là khoảng trắng căn lề của psql lọt vào biến.
psql_value() { docker exec -i "$PG_CONTAINER" psql -tA -U "$POSTGRES_USER" "$@" | tr -d '[:space:]'; }

# Chạy mc trong container tạm cùng mạng MinIO. Script truyền qua stdin và mật khẩu đi
# bằng biến môi trường, không nằm trên dòng lệnh (nơi `ps` của mọi user đều đọc được).
mc_run() {
  local mounts=()
  while [ "${1:-}" = "-v" ]; do mounts+=( -v "$2" ); shift 2; done
  docker run --rm -i --network "$MINIO_NETWORK" ${mounts[@]+"${mounts[@]}"} \
    -e MC_USER="$MINIO_ROOT_USER" -e MC_PASS="$MINIO_ROOT_PASSWORD" \
    --entrypoint sh minio/mc -s
}
MC_LOGIN='mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null'

# Vá dump ngay trên đường ống nạp.
#
# Các bản dump tạo trước migration V64 chứa `search_normalize` gọi `unaccent` không kèm
# schema. pg_dump đặt search_path rỗng trong file dump (chống chiếm quyền qua schema
# giả) nên cái tên trần đó không tra ra được, và việc nạp DỪNG ngay tại lệnh CREATE
# INDEX đầu tiên dùng tới nó — dữ liệu đã vào nhưng index và ràng buộc phía sau thì
# không. Sửa đúng một biểu thức, kết quả hàm không đổi một ký tự nào.
#
# Dump đã vá thì phép thay này không khớp gì cả, nên để nguyên cho mọi bản.
patch_dump_stream() {
  sed "s/unaccent('unaccent', \$1)/public.unaccent('public.unaccent'::regdictionary, \$1)/g"
}

# Dấu vân tay đủ rẻ để so hai database.
core_counts() {
  psql_value -d "$1" -c "SELECT (SELECT count(*) FROM users) || '/' || (SELECT count(*) FROM messages);"
}

# Kiểm kết nối trước khi làm gì — hỏng ở đây thì lỗi thô của psql chẳng nói được điều
# gì hữu ích, mà người đọc nó thường đang giữa một sự cố.
psql_value -d postgres -c 'SELECT 1' >/dev/null 2>&1 || die \
  "không kết nối được Postgres (container '$PG_CONTAINER', user '$POSTGRES_USER').
       Kiểm tra: docker ps | grep postgres
       Nếu tên container hoặc user khác, sửa PG_CONTAINER / POSTGRES_USER trong .env."

say ""
say "==> Bản backup : $TS"
say "    Nguồn      : $SRC_DIR"
say "    Database   : $POSTGRES_DB (container $PG_CONTAINER)"
say "    Kho tệp    : $MINIO_BUCKET + $APP_AVATAR_BUCKET (mạng $MINIO_NETWORK)"
say ""

# ------------------------------------------------------ 4. Diễn tập

run_drill() {
  # drill_db / drill_bucket KHÔNG được là biến cục bộ: cleanup_drill chạy từ trap EXIT,
  # tức là sau khi hàm này đã kết thúc và biến cục bộ không còn tồn tại — dưới `set -u`
  # đó là lỗi "unbound variable" ngay sau dòng kết luận, và mã thoát khác 0 làm
  # setup-backup.sh tưởng diễn tập thất bại.
  drill_db="restore_drill_${TS//-/_}"
  drill_bucket="restore-drill-${TS}"
  local failures=0

  # Dọn tàn dư của lần diễn tập trước bị ngắt giữa chừng, và dọn lại khi thoát dù vì lý
  # do gì. Diễn tập để lại rác trên máy production là phản tác dụng.
  #
  # Hàm này KHÔNG được đụng tới TMP_DIR: nó chạy cả ở đầu, mà TMP_DIR lúc đó đang giữ
  # dữ liệu vừa bung từ gói .tar và file log của bước nạp sắp tới. Việc xoá TMP_DIR chỉ
  # thuộc về trap EXIT.
  cleanup_drill() {
    psql_run -d postgres -c "DROP DATABASE IF EXISTS $drill_db;" >/dev/null 2>&1 || true
    mc_run <<EOF >/dev/null 2>&1 || true
$MC_LOGIN
mc rb --force "local/$drill_bucket" || true
EOF
  }
  trap 'cleanup_drill; cleanup_tmp' EXIT
  cleanup_drill

  say "==> DIỄN TẬP — nạp vào database tạm '$drill_db'. KHÔNG chạm '$POSTGRES_DB'."
  psql_run -d postgres -c "CREATE DATABASE $drill_db;" >/dev/null

  say "==> Nạp dump Postgres..."
  # ON_ERROR_STOP=1 là cả điểm mấu chốt: một dump nạp "gần hết" mà vẫn báo thành công
  # còn tệ hơn dump hỏng hẳn, vì nó cho cảm giác an toàn sai.
  #
  # Giữ stderr lại và IN RA khi hỏng. Một bài kiểm tra chỉ nói "thất bại" mà không nói
  # thất bại ở đâu thì bắt người đọc phải tự dựng lại toàn bộ thí nghiệm bằng tay.
  local load_log="$TMP_DIR/psql-load.log"
  if gunzip -c "$PG_DUMP_FILE" | patch_dump_stream | psql_run -q -v ON_ERROR_STOP=1 -d "$drill_db" >/dev/null 2>"$load_log"; then
    say "    ✓ dump nạp trọn vẹn, không lỗi"
  else
    say "    ✗ dump nạp KHÔNG trọn vẹn — lỗi Postgres báo về:" >&2
    sed 's/^/      /' "$load_log" | tail -n 10 >&2
    failures=$((failures + 1))
  fi

  say "==> Đối chiếu số liệu (users/messages)..."
  local live drill
  live="$(core_counts "$POSTGRES_DB" 2>/dev/null || echo 'không đọc được')"
  drill="$(core_counts "$drill_db" 2>/dev/null || echo 'không đọc được')"
  say "    đang chạy : $live"
  say "    khôi phục : $drill"
  if [ "$live" = "$drill" ]; then
    say "    ✓ khớp"
  else
    # Lệch chút là bình thường nếu có người dùng hoạt động sau thời điểm chụp backup.
    say "    ! lệch — bình thường nếu có hoạt động sau $TS; lệch nhiều thì phải xem lại"
  fi

  say "==> Khôi phục thử kho tệp vào bucket tạm..."
  mc_run -v "$MINIO_SNAPSHOT:/data:ro" <<EOF
$MC_LOGIN
mc mb -p "local/$drill_bucket" >/dev/null
mc mirror --overwrite "/data/$MINIO_BUCKET" "local/$drill_bucket" >/dev/null
echo "    đang chạy : \$(mc ls --recursive "local/$MINIO_BUCKET" 2>/dev/null | wc -l) tệp"
echo "    khôi phục : \$(mc ls --recursive "local/$drill_bucket" | wc -l) tệp"
EOF

  say "==> Kiểm gói cấu hình..."
  if [ -f "$CONFIG_FILE" ]; then
    # Liệt kê ra file MỘT lần rồi mới tìm, thay vì `tar | grep -q` cho từng tên.
    # `grep -q` thoát ngay khi thấy dòng khớp đầu tiên, làm tar đứt ống giữa chừng; dưới
    # `pipefail` cả câu lệnh bị tính là thất bại và một file CÓ THẬT bị báo là mất. Càng
    # khớp sớm càng dễ dính — .env nằm dòng đầu nên gần như luôn dính, license.key ở
    # dòng năm thì thoát, đúng kiểu lỗi lúc được lúc không.
    local config_entries="$TMP_DIR/config-entries.txt"
    tar -tzf "$CONFIG_FILE" > "$config_entries"
    for required in .env license.key; do
      # tar ghi đường dẫn là ".env" hay "./.env" tuỳ cách đóng gói — chấp nhận cả hai.
      if grep -qE "(^|/)${required//./\\.}\$" "$config_entries"; then
        say "    ✓ $required"
      else
        say "    ✗ $required THIẾU — khôi phục xong hệ thống sẽ không chạy được" >&2
        failures=$((failures + 1))
      fi
    done
  else
    say "    ✗ không có gói cấu hình cho bản này" >&2
    failures=$((failures + 1))
  fi

  say ""
  if [ "$failures" -eq 0 ]; then
    say "==> KẾT LUẬN: backup $TS DÙNG ĐƯỢC. Đã dọn sạch database và bucket tạm."
  else
    say "==> KẾT LUẬN: backup $TS CÓ VẤN ĐỀ — $failures mục thất bại." >&2
    exit 1
  fi
}

# ------------------------------------------------------ 5. Khôi phục thật

run_apply() {
  say "!!! KHÔI PHỤC THẬT — GHI ĐÈ database '$POSTGRES_DB' và bucket '$MINIO_BUCKET'."
  say "!!! Mọi dữ liệu phát sinh sau $TS sẽ MẤT."
  [ "$WITH_CONFIG" -eq 1 ] && say "!!! --with-config: sẽ ghi đè cả .env / license.key ở thư mục hiện tại."
  say ""
  printf 'Gõ đúng chữ KHOI PHUC để tiếp tục: '
  read -r confirm
  [ "$confirm" = "KHOI PHUC" ] || die "đã huỷ."

  # Kịch bản tệ nhất không phải "backup hỏng" mà là "khôi phục nhầm bản, và cái vừa bị
  # ghi đè cũng không còn". Chụp lại trước khi xoá, kể cả khi đang vội.
  local safety="./pre-restore_$(date +%Y%m%d-%H%M%S).sql.gz"
  if psql_value -d "$POSTGRES_DB" -c 'SELECT 1' >/dev/null 2>&1; then
    say "==> Chụp bản an toàn của dữ liệu hiện tại → $safety"
    docker exec "$PG_CONTAINER" pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" | gzip > "$safety"
  else
    say "==> Database '$POSTGRES_DB' chưa tồn tại — máy mới, không cần bản an toàn."
  fi

  # Backend còn chạy là còn ghi vào giữa chừng, và connection của nó chặn DROP DATABASE.
  if [ -n "$BACKEND_CONTAINER" ]; then
    say "==> Dừng backend ($BACKEND_CONTAINER)..."
    docker stop "$BACKEND_CONTAINER" >/dev/null 2>&1 || true
    restart_backend() { say "==> Bật lại backend..."; docker start "$BACKEND_CONTAINER" >/dev/null 2>&1 || true; }
    trap 'restart_backend; cleanup_tmp' EXIT
  fi

  say "==> Tạo lại database '$POSTGRES_DB'..."
  psql_run -d postgres -c "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname='$POSTGRES_DB' AND pid<>pg_backend_pid();" >/dev/null
  psql_run -d postgres -c "DROP DATABASE IF EXISTS $POSTGRES_DB;" >/dev/null
  psql_run -d postgres -c "CREATE DATABASE $POSTGRES_DB OWNER $POSTGRES_USER;" >/dev/null

  say "==> Nạp dump Postgres..."
  gunzip -c "$PG_DUMP_FILE" | patch_dump_stream | psql_run -q -v ON_ERROR_STOP=1 -d "$POSTGRES_DB" >/dev/null
  say "    ✓ $(core_counts "$POSTGRES_DB") (users/messages)"

  say "==> Khôi phục kho tệp MinIO..."
  # --remove để bucket khớp đúng snapshot. Thiếu nó thì file đã xoá sau thời điểm backup
  # sẽ sống lại và bucket rơi vào một trạng thái chưa từng tồn tại.
  mc_run -v "$MINIO_SNAPSHOT:/data:ro" <<EOF
$MC_LOGIN
mc mb -p "local/$MINIO_BUCKET" >/dev/null
mc mb -p "local/$APP_AVATAR_BUCKET" >/dev/null
mc mirror --overwrite --remove "/data/$MINIO_BUCKET" "local/$MINIO_BUCKET" >/dev/null
mc mirror --overwrite --remove "/data/$APP_AVATAR_BUCKET" "local/$APP_AVATAR_BUCKET" >/dev/null
echo "    ✓ \$(mc ls --recursive "local/$MINIO_BUCKET" | wc -l) tệp đính kèm, \$(mc ls --recursive "local/$APP_AVATAR_BUCKET" | wc -l) avatar"
EOF

  if [ "$WITH_CONFIG" -eq 1 ] && [ -f "$CONFIG_FILE" ]; then
    say "==> Bung file cấu hình ra thư mục hiện tại..."
    tar -xzf "$CONFIG_FILE" -C .
    say "    ✓ đã ghi .env, license.key, compose, nginx. Chạy: docker compose up -d"
  fi

  say ""
  say "==> Khôi phục xong bản $TS."
  [ -f "$safety" ] && say "    Dữ liệu cũ vẫn còn ở: $safety"
  [ "$WITH_CONFIG" -eq 0 ] && [ -f "$CONFIG_FILE" ] && \
    say "    File cấu hình KHÔNG bị đụng tới. Cần lấy: tar -xzf $CONFIG_FILE .env license.key"
}

case "$MODE" in
  drill) run_drill ;;
  apply) run_apply ;;
esac
