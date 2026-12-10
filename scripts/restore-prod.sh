#!/usr/bin/env bash
# Khôi phục dữ liệu từ bản backup của backup-prod.sh.
#
# Đưa cho script một gói backup — nó tự lo phần còn lại. Không cần đứng đúng thư mục,
# không cần .env có sẵn: cấu hình (tên DB, user, bucket) nằm ngay trong gói backup nên
# script đọc từ đó khi máy chưa có gì. Đây là điểm mấu chốt cho kịch bản tệ nhất —
# mất cả VPS, dựng máy mới trắng, trong tay chỉ có một file backup (và khoá, nếu đã mã hoá).
#
# Dùng:
#   ./restore-prod.sh                          # diễn tập bản mới nhất trong ./backups
#   ./restore-prod.sh full_20260823-064441.tar # diễn tập từ gói mang đi
#   ./restore-prod.sh /media/usb/backups       # diễn tập từ thư mục backup bất kỳ
#   ./restore-prod.sh --list                   # xem có những bản nào
#   ./restore-prod.sh --verify                 # kiểm toàn vẹn bản mã hoá, KHÔNG cần khoá
#
#   ./restore-prod.sh --key /media/usb/backup-key-3f9a1c0b7d2e.age          # diễn tập đầy đủ bản mã hoá
#   ./restore-prod.sh full_20260823-064441.tar --apply --key <file khoá>   # KHÔI PHỤC THẬT
#   ./restore-prod.sh full_20260823-064441.tar --apply --key <file khoá> --with-config
#
# Cờ:
#   (không có)      Diễn tập: nạp vào database + bucket tạm, đối chiếu, rồi tự dọn.
#                   Không chạm dữ liệu thật. Bản mã hoá mà không có --key thì chỉ kiểm
#                   toàn vẹn (máy chủ không giữ khoá giải mã — đúng thiết kế).
#   --key FILE      Khoá giải mã do người giữ khoá mang tới (file backup-key-<id>.age, hỏi
#                   mật khẩu). Chỉ được giải mã vào thư mục tạm và bị xoá khi script thoát.
#   --verify        Kiểm toàn vẹn đầy đủ (băm lại mọi file theo manifest), không cần khoá.
#   --apply         Khôi phục thật, ghi đè database và bucket. Hỏi xác nhận.
#   --with-config   Kèm --apply: bung cả .env / license.key / compose ra thư mục hiện
#                   tại. Chỉ dùng khi dựng máy mới; trên máy đang chạy thì đừng.
#   --list          Liệt kê các bản backup tìm thấy.
#
# Mã thoát: 0 thành công · 1 lỗi chung · 2 khoá không mở được bản này · 3 bản không toàn vẹn.
#
# Chạy bằng sudo nếu user không thuộc nhóm docker.
set -euo pipefail

EXIT_WRONG_KEY=2
EXIT_NOT_INTACT=3

MODE="drill"
WITH_CONFIG=0
SOURCE=""
KEY_FILE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --apply)       MODE="apply" ;;
    --drill)       MODE="drill" ;;
    --list)        MODE="list" ;;
    --verify)      MODE="verify" ;;
    --with-config) WITH_CONFIG=1 ;;
    --key)         KEY_FILE="${2:?--key cần đường dẫn file khoá}"; shift ;;
    -h|--help)     sed -n '2,38p' "$0"; exit 0 ;;
    *)             SOURCE="$1" ;;
  esac
  shift
done

die() { echo "LỖI: $*" >&2; exit 1; }
say() { echo "$*"; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/backup-crypto.sh
source "$SCRIPT_DIR/lib/backup-crypto.sh"
# shellcheck source=lib/mc-helper.sh
source "$SCRIPT_DIR/lib/mc-helper.sh"

# Thư mục tạm dùng chung cho mọi thứ phải bung ra: gói .tar, khoá giải mã, cấu hình đã giải
# mã. 0700 vì có thể chứa khoá. Dọn khi thoát dù thành công hay lỗi — restore để lại rác (nhất
# là khoá giải mã) trên máy đang sự cố là tệ.
TMP_DIR="$(mktemp -d)"
chmod 700 "$TMP_DIR"
cleanup_tmp() {
  mc_helper_stop
  rm -rf -- "${TMP_DIR:?}"
}
trap cleanup_tmp EXIT

# ------------------------------------------------------ 1. Tìm nguồn backup

# Trả về thư mục chứa các thành phần pg_<TS>… / config_<TS>… / minio(enc)_<TS>/.
# Nguồn có thể là gói .tar mang đi, một thư mục backup, hay không gì cả.
resolve_source() {
  local src="$1" candidate

  if [ -z "$src" ]; then
    for candidate in ./backups /opt/app-chat/backups .; do
      if compgen -G "$candidate/pg_*.sql.gz" >/dev/null 2>&1 \
         || compgen -G "$candidate/manifest_*.txt" >/dev/null 2>&1; then
        echo "$candidate"; return
      fi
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

# Bản dạng rõ nhận ra bằng pg_<TS>.sql.gz, bản mã hoá bằng manifest_<TS>.txt. Bản mã hoá
# hỏng giữa chừng không bao giờ có manifest, nên không bị chọn nhầm.
list_timestamps() {
  {
    find "$SRC_DIR" -maxdepth 1 -name 'pg_*.sql.gz' | sed -e 's|.*/pg_||' -e 's|\.sql\.gz$||'
    find "$SRC_DIR" -maxdepth 1 -name 'manifest_*.txt' | sed -e 's|.*/manifest_||' -e 's|\.txt$||'
  } | sort -u
}

if [ "$MODE" = "list" ]; then
  say "Các bản backup trong $SRC_DIR:"
  list_timestamps | while read -r ts; do
    [ -n "$ts" ] || continue
    if [ -f "$SRC_DIR/manifest_${ts}.txt" ]; then
      say "  $ts   mã hoá ✓ (key-id $(crypto_manifest_key_id "$SRC_DIR/manifest_${ts}.txt"))   pg $(du -h "$SRC_DIR/pg_${ts}.sql.gz.age" 2>/dev/null | cut -f1)"
    else
      size="$(du -h "$SRC_DIR/pg_${ts}.sql.gz" | cut -f1)"
      minio_mark="$([ -d "$SRC_DIR/minio_${ts}" ] && echo 'minio ✓' || echo 'minio ✗')"
      cfg_mark="$([ -f "$SRC_DIR/config_${ts}.tar.gz" ] && echo 'config ✓' || echo 'config ✗')"
      say "  $ts   mã hoá ✗   pg $size   $minio_mark   $cfg_mark"
    fi
  done
  exit 0
fi

TS="$(list_timestamps | tail -n1)"
[ -n "$TS" ] || die "không có bản backup nào trong $SRC_DIR."

ENCRYPTED_SET=0
if [ -f "$SRC_DIR/manifest_${TS}.txt" ]; then
  ENCRYPTED_SET=1
  PG_DUMP_FILE="$SRC_DIR/pg_${TS}.sql.gz.age"
  CONFIG_FILE="$SRC_DIR/config_${TS}.tar.gz.age"
  MINIO_SNAPSHOT="$(cd "$SRC_DIR" && pwd)/minioenc_${TS}"
else
  PG_DUMP_FILE="$SRC_DIR/pg_${TS}.sql.gz"
  CONFIG_FILE="$SRC_DIR/config_${TS}.tar.gz"
  MINIO_SNAPSHOT="$(cd "$SRC_DIR" && pwd)/minio_${TS}"
fi
[ -d "$MINIO_SNAPSHOT" ] || die "thiếu snapshot kho tệp $MINIO_SNAPSHOT."

# Trạng thái diễn tập ghi cạnh các bản sao lưu (check-protection.sh đọc ở đó). Gói .tar được
# bung vào thư mục tạm thì ghi vào ./backups của máy này.
STATE_DIR="$SRC_DIR"
[ "$SRC_DIR" = "$TMP_DIR" ] && STATE_DIR="./backups"

# ------------------------------------------------------ 2. Toàn vẹn và khoá (bản mã hoá)

# Kiểm TRƯỚC mọi thao tác ghi (FR-010): bản bị sửa/hỏng hay khoá sai thì dừng ở đây, dữ liệu
# đang chạy còn nguyên.
verify_integrity_or_exit() {
  say "==> Kiểm toàn vẹn bản $TS theo manifest (băm lại mọi file)..."
  if ! crypto_manifest_verify "$SRC_DIR" "$TS" full; then
    echo "LỖI: bản sao lưu $TS không toàn vẹn — KHÔNG khôi phục bản này." >&2
    exit "$EXIT_NOT_INTACT"
  fi
  say "    ✓ toàn vẹn (key-id $(crypto_manifest_key_id "$SRC_DIR/manifest_${TS}.txt"))"
}

IDENTITY=""
DECRYPTED_CONFIG="$TMP_DIR/config.tar.gz"

decrypt_with_key() {
  age -d -i "$IDENTITY" "$1"
}

# Khoá đúng = cùng key ID với manifest VÀ giải mã được thật. Giải mã luôn gói cấu hình (nhỏ)
# vào thư mục tạm: vừa chứng minh khoá, vừa có .env cho máy mới dựng.
load_key_or_exit() {
  crypto_require_age
  IDENTITY="$(crypto_identity_from_file "$KEY_FILE" "$TMP_DIR")" || exit "$EXIT_WRONG_KEY"
  local wanted given
  wanted="$(crypto_manifest_key_id "$SRC_DIR/manifest_${TS}.txt")"
  given="$(crypto_key_id "$(crypto_identity_recipient "$IDENTITY")")"
  if [ "$wanted" != "$given" ] || ! decrypt_with_key "$CONFIG_FILE" > "$DECRYPTED_CONFIG" 2>/dev/null; then
    echo "LỖI: khoá không mở được bản sao lưu này (bản cần key-id $wanted, khoá đưa vào là $given)." >&2
    exit "$EXIT_WRONG_KEY"
  fi
  say "    ✓ khoá đúng (key-id $given)"
}

if [ "$ENCRYPTED_SET" = 1 ]; then
  verify_integrity_or_exit
  if [ "$MODE" = "verify" ]; then
    say "==> KẾT LUẬN: bản $TS TOÀN VẸN. Cần khoá giải mã để diễn tập đầy đủ: --key <file khoá>"
    exit 0
  fi
  if [ -z "$KEY_FILE" ]; then
    [ "$MODE" = "apply" ] && die "bản $TS đã mã hoá — cần --key <file khoá của người giữ khoá>."
    say "==> Máy chủ không giữ khoá giải mã (đúng thiết kế) nên dừng ở mức kiểm toàn vẹn."
    say "    Diễn tập đầy đủ: người giữ khoá chạy lại với --key <file backup-key-*.age>"
    exit 0
  fi
  load_key_or_exit
else
  say "!!  Bản $TS ở DẠNG RÕ (tạo trước khi bật mã hoá hoặc chưa có khoá)."
  if [ "$MODE" = "verify" ]; then
    [ -f "$PG_DUMP_FILE" ] && [ -f "$CONFIG_FILE" ] || die "bản $TS thiếu thành phần."
    say "==> Bản dạng rõ không có manifest để kiểm sâu; đủ thành phần. Chạy diễn tập để chắc chắn."
    exit 0
  fi
fi

# ------------------------------------------------------ 3. Lấy cấu hình

# Ưu tiên .env của máy đang chạy; không có thì lấy .env từ chính gói backup. Nhờ vậy script
# chạy được trên máy mới dựng, nơi chưa có gì ngoài file backup vừa chép sang.
ENV_FILE=""
if [ -f .env ]; then
  ENV_FILE=".env"
  say "==> Cấu hình: .env của máy này"
else
  config_plain="$CONFIG_FILE"
  [ "$ENCRYPTED_SET" = 1 ] && config_plain="$DECRYPTED_CONFIG"
  if [ -f "$config_plain" ] && tar -xzf "$config_plain" -C "$TMP_DIR" .env 2>/dev/null; then
    ENV_FILE="$TMP_DIR/.env"
    say "==> Cấu hình: lấy từ gói backup (máy này chưa có .env)"
  else
    die "không tìm thấy cấu hình. Cần .env ở thư mục hiện tại, hoặc gói cấu hình của bản backup có chứa .env."
  fi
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

# ------------------------------------------------------ 4. Tiện ích Docker

psql_run() { docker exec -i "$PG_CONTAINER" psql -U "$POSTGRES_USER" "$@"; }
# -tA cho mọi truy vấn script đọc: thiếu nó là khoảng trắng căn lề của psql lọt vào biến.
# KHÔNG -i: truy vấn không cần stdin, mà nối stdin thì docker exec nuốt luôn câu xác nhận
# "KHOI PHUC" người vận hành gõ (hoặc truyền qua ống) ở bước sau.
psql_value() { docker exec "$PG_CONTAINER" psql -tA -U "$POSTGRES_USER" "$@" | tr -d '[:space:]'; }

# Chạy mc trong container tạm cùng mạng MinIO. Script truyền qua stdin và mật khẩu đi
# bằng biến môi trường, không nằm trên dòng lệnh (nơi `ps` của mọi user đều đọc được).
mc_run() {
  local mounts=()
  while [ "${1:-}" = "-v" ]; do mounts+=( -v "$2" ); shift 2; done
  docker run --rm -i --network "$MINIO_NETWORK" ${mounts[@]+"${mounts[@]}"} \
    -e MC_USER="$MINIO_ROOT_USER" -e MC_PASS="$MINIO_ROOT_PASSWORD" \
    --entrypoint sh minio/mc -s
}
# shellcheck disable=SC2016  # $MC_USER/$MC_PASS mở rộng BÊN TRONG container
MC_LOGIN='mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null'

# Vá dump ngay trên đường ống nạp.
#
# Các bản dump tạo trước migration V64 chứa `search_normalize` gọi `unaccent` không kèm
# schema. pg_dump đặt search_path rỗng trong file dump (chống chiếm quyền qua schema
# giả) nên cái tên trần đó không tra ra được, và việc nạp DỪNG ngay tại lệnh CREATE
# INDEX đầu tiên dùng tới nó. Sửa đúng một biểu thức, kết quả hàm không đổi một ký tự nào.
# Dump đã vá thì phép thay này không khớp gì cả, nên để nguyên cho mọi bản.
patch_dump_stream() {
  sed "s/unaccent('unaccent', \$1)/public.unaccent('public.unaccent'::regdictionary, \$1)/g"
}

# Dump SQL dạng rõ ra stdout, bất kể bản sao lưu có mã hoá hay không.
dump_sql_stream() {
  if [ "$ENCRYPTED_SET" = 1 ]; then
    decrypt_with_key "$PG_DUMP_FILE" | gunzip
  else
    gunzip -c "$PG_DUMP_FILE"
  fi
}

# Danh sách objectKey của <bucket> trong snapshot mã hoá, lấy từ manifest (đã kiểm toàn vẹn).
encrypted_snapshot_keys() {
  local bucket="$1" prefix="minioenc_${TS}/$1/" sha size path
  while read -r sha size path; do
    case "$path" in
      "$prefix"*) path="${path#"$prefix"}"; printf '%s\n' "${path%.age}" ;;
    esac
  done < <(tail -n +2 "$SRC_DIR/manifest_${TS}.txt") | LC_ALL=C sort
}

# Nạp lại mọi object của <bucket> trong snapshot mã hoá vào <đích> (giải mã trên máy chủ, đẩy
# qua container mc helper). Không ghi bản dạng rõ nào xuống đĩa.
restore_encrypted_bucket() {
  local bucket="$1" target_bucket="$2" key restored=0
  mc_helper mb -p "local/$target_bucket" >/dev/null
  while IFS= read -r key; do
    [ -n "$key" ] || continue
    decrypt_with_key "$MINIO_SNAPSHOT/$bucket/$key.age" | mc_helper_pipe_into "local/$target_bucket/$key" >/dev/null
    restored=$((restored + 1))
  done < <(encrypted_snapshot_keys "$bucket")
  echo "$restored"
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
say "==> Bản backup : $TS ($([ "$ENCRYPTED_SET" = 1 ] && echo 'mã hoá' || echo 'dạng rõ'))"
say "    Nguồn      : $SRC_DIR"
say "    Database   : $POSTGRES_DB (container $PG_CONTAINER)"
say "    Kho tệp    : $MINIO_BUCKET + $APP_AVATAR_BUCKET (mạng $MINIO_NETWORK)"
say ""

# ------------------------------------------------------ 5. Diễn tập

run_drill() {
  # drill_db / drill_bucket KHÔNG được là biến cục bộ: cleanup_drill chạy từ trap EXIT,
  # tức là sau khi hàm này đã kết thúc và biến cục bộ không còn tồn tại — dưới `set -u`
  # đó là lỗi "unbound variable" ngay sau dòng kết luận.
  drill_db="restore_drill_${TS//-/_}"
  drill_bucket="restore-drill-${TS}"
  local failures=0

  # Dọn tàn dư của lần diễn tập trước bị ngắt giữa chừng, và dọn lại khi thoát dù vì lý
  # do gì. Hàm này KHÔNG được đụng tới TMP_DIR: nó chạy cả ở đầu, mà TMP_DIR lúc đó đang
  # giữ dữ liệu vừa bung và khoá giải mã. Việc xoá TMP_DIR chỉ thuộc về trap EXIT.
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
  # còn tệ hơn dump hỏng hẳn, vì nó cho cảm giác an toàn sai. Giữ stderr và IN RA khi hỏng.
  local load_log="$TMP_DIR/psql-load.log"
  if dump_sql_stream | patch_dump_stream | psql_run -q -v ON_ERROR_STOP=1 -d "$drill_db" >/dev/null 2>"$load_log"; then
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
  if [ "$ENCRYPTED_SET" = 1 ]; then
    mc_helper_start
    local restored
    restored="$(restore_encrypted_bucket "$MINIO_BUCKET" "$drill_bucket")"
    say "    đang chạy : $(mc_helper ls --recursive "local/$MINIO_BUCKET" 2>/dev/null | wc -l | tr -d '[:space:]') tệp"
    say "    khôi phục : $restored tệp (đã giải mã)"
    mc_helper_stop
  else
    mc_run -v "$MINIO_SNAPSHOT:/data:ro" <<EOF
$MC_LOGIN
mc mb -p "local/$drill_bucket" >/dev/null
mc mirror --overwrite "/data/$MINIO_BUCKET" "local/$drill_bucket" >/dev/null
echo "    đang chạy : \$(mc ls --recursive "local/$MINIO_BUCKET" 2>/dev/null | wc -l) tệp"
echo "    khôi phục : \$(mc ls --recursive "local/$drill_bucket" | wc -l) tệp"
EOF
  fi

  say "==> Kiểm gói cấu hình..."
  local config_plain="$CONFIG_FILE"
  [ "$ENCRYPTED_SET" = 1 ] && config_plain="$DECRYPTED_CONFIG"
  if [ -f "$config_plain" ]; then
    # Liệt kê ra file MỘT lần rồi mới tìm, thay vì `tar | grep -q` cho từng tên: grep -q
    # thoát sớm làm tar đứt ống và dưới `pipefail` một file CÓ THẬT bị báo là mất.
    local config_entries="$TMP_DIR/config-entries.txt"
    tar -tzf "$config_plain" > "$config_entries"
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
    if [ "$ENCRYPTED_SET" = 1 ]; then
      mkdir -p "$STATE_DIR"
      printf 'ts=%s backup=%s result=ok\n' "$(date +%Y%m%d-%H%M%S)" "$TS" > "$STATE_DIR/.last-full-drill"
    fi
    say "==> KẾT LUẬN: backup $TS DÙNG ĐƯỢC. Đã dọn sạch database, bucket tạm và khoá giải mã."
  else
    say "==> KẾT LUẬN: backup $TS CÓ VẤN ĐỀ — $failures mục thất bại." >&2
    exit 1
  fi
}

# ------------------------------------------------------ 6. Khôi phục thật

restore_file_store_apply() {
  if [ "$ENCRYPTED_SET" = 1 ]; then
    mc_helper_start
    local bucket attachments avatars
    attachments="$(restore_encrypted_bucket "$MINIO_BUCKET" "$MINIO_BUCKET")"
    avatars="$(restore_encrypted_bucket "$APP_AVATAR_BUCKET" "$APP_AVATAR_BUCKET")"
    # Object có trên MinIO nhưng không có trong snapshot = phát sinh sau thời điểm sao lưu.
    # Xoá để bucket khớp đúng snapshot, như --remove của nhánh dạng rõ.
    for bucket in "$MINIO_BUCKET" "$APP_AVATAR_BUCKET"; do
      LC_ALL=C comm -23 <(mc_helper_list_objects "$bucket" | cut -f1) <(encrypted_snapshot_keys "$bucket") \
        | while IFS= read -r key; do
            [ -n "$key" ] && mc_helper rm "local/$bucket/$key" >/dev/null
          done
    done
    mc_helper_stop
    say "    ✓ $attachments tệp đính kèm, $avatars avatar (đã giải mã)"
    return
  fi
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
}

run_apply() {
  say "!!! KHÔI PHỤC THẬT — GHI ĐÈ database '$POSTGRES_DB' và bucket '$MINIO_BUCKET'."
  say "!!! Mọi dữ liệu phát sinh sau $TS sẽ MẤT."
  [ "$WITH_CONFIG" -eq 1 ] && say "!!! --with-config: sẽ ghi đè cả .env / license.key ở thư mục hiện tại."
  say ""

  # Bản mã hoá: giải mã thử TRỌN dump trước khi xoá gì (FR-010). Manifest đã chứng minh file
  # không đổi; bước này chứng minh thêm rằng dump giải nén được tới byte cuối.
  if [ "$ENCRYPTED_SET" = 1 ]; then
    say "==> Giải mã thử toàn bộ dump trước khi đụng dữ liệu..."
    dump_sql_stream > /dev/null || die "dump không giải mã/giải nén được — dừng, dữ liệu hiện tại còn nguyên."
    say "    ✓ dump đọc được trọn vẹn"
  fi

  printf 'Gõ đúng chữ KHOI PHUC để tiếp tục: '
  read -r confirm
  [ "$confirm" = "KHOI PHUC" ] || die "đã huỷ."

  # Kịch bản tệ nhất không phải "backup hỏng" mà là "khôi phục nhầm bản, và cái vừa bị
  # ghi đè cũng không còn". Chụp lại trước khi xoá, kể cả khi đang vội.
  local safety
  safety="./pre-restore_$(date +%Y%m%d-%H%M%S).sql.gz"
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
  dump_sql_stream | patch_dump_stream | psql_run -q -v ON_ERROR_STOP=1 -d "$POSTGRES_DB" >/dev/null
  say "    ✓ $(core_counts "$POSTGRES_DB") (users/messages)"

  say "==> Khôi phục kho tệp MinIO..."
  restore_file_store_apply

  local config_plain="$CONFIG_FILE"
  [ "$ENCRYPTED_SET" = 1 ] && config_plain="$DECRYPTED_CONFIG"
  if [ "$WITH_CONFIG" -eq 1 ] && [ -f "$config_plain" ]; then
    say "==> Bung file cấu hình ra thư mục hiện tại..."
    tar -xzf "$config_plain" -C .
    say "    ✓ đã ghi .env, license.key, compose, nginx. Chạy: docker compose up -d"
  fi

  say ""
  say "==> Khôi phục xong bản $TS."
  [ -f "$safety" ] && say "    Dữ liệu cũ vẫn còn ở: $safety"
  if [ "$WITH_CONFIG" -eq 0 ] && [ "$ENCRYPTED_SET" = 0 ] && [ -f "$CONFIG_FILE" ]; then
    say "    File cấu hình KHÔNG bị đụng tới. Cần lấy: tar -xzf $CONFIG_FILE .env license.key"
  fi
  if [ "$WITH_CONFIG" -eq 0 ] && [ "$ENCRYPTED_SET" = 1 ]; then
    say "    File cấu hình KHÔNG bị đụng tới. Cần lấy: chạy lại với --with-config trên máy mới."
  fi
}

case "$MODE" in
  drill) run_drill ;;
  apply) run_apply ;;
esac
