#!/usr/bin/env bash
# Kiểm tra bảo vệ dữ liệu lưu trữ (feature 048, FR-021). Chạy từ thư mục cài đặt.
#
#   sudo ./scripts/check-protection.sh            # bảng Đạt/Chưa đạt kèm lệnh khắc phục
#   sudo ./scripts/check-protection.sh --json     # cho máy đọc
#   sudo ./scripts/check-protection.sh --backups /mnt/backups
#
# Mã thoát: 0 = mọi mục Đạt, 1 = có mục Chưa đạt. Chỉ đọc, không sửa gì. Không in giá trị bí
# mật nào — chỉ tên biến (FR-008).
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/backup-crypto.sh
source "$SCRIPT_DIR/lib/backup-crypto.sh"

MAX_BACKUP_AGE_HOURS=26
MAX_FULL_DRILL_AGE_DAYS=90
MIN_SECRET_LENGTH=16
ADMIN_PORTS="5432 6379 9000 9001"
SECRET_VARS="APP_JWT_SECRET CENTRIFUGO_API_KEY CENTRIFUGO_HMAC_SECRET POSTGRES_PASSWORD REDIS_PASSWORD
MINIO_ROOT_PASSWORD LIVEKIT_API_SECRET CENTRIFUGO_ADMIN_PASSWORD CENTRIFUGO_ADMIN_SECRET"
WEAK_SECRET_PATTERN='thay_the_bang|CHANGE_ME|minioadmin|changeme'

OUTPUT_JSON=0
BACKUP_DIR="./backups"
while [ $# -gt 0 ]; do
  case "$1" in
    --json)    OUTPUT_JSON=1 ;;
    --backups) BACKUP_DIR="${2:?--backups cần thư mục}"; shift ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *)         echo "LỖI: không hiểu tham số '$1'" >&2; exit 1 ;;
  esac
  shift
done

read_env() {
  [ -f .env ] || return 0
  sed -n "s/^[[:space:]]*$1=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//'
}

# Giá trị key=value trong một file trạng thái một dòng (.last-backup, .last-full-drill).
state_field() {
  [ -f "$1" ] || return 0
  tr ' ' '\n' < "$1" | sed -n "s/^$2=//p" | head -n1
}

# <TS> dạng YYYYmmdd-HHMMSS (giờ máy) → giây epoch. GNU date (VPS) dùng -d, BSD (macOS) dùng -j.
ts_to_epoch() {
  local ts="$1"
  [[ "$ts" =~ ^([0-9]{4})([0-9]{2})([0-9]{2})-([0-9]{2})([0-9]{2})([0-9]{2})$ ]] || return 1
  date -d "${BASH_REMATCH[1]}-${BASH_REMATCH[2]}-${BASH_REMATCH[3]} ${BASH_REMATCH[4]}:${BASH_REMATCH[5]}:${BASH_REMATCH[6]}" +%s 2>/dev/null \
    || date -j -f %Y%m%d-%H%M%S "$ts" +%s 2>/dev/null
}

age_in_hours() {
  local epoch
  epoch="$(ts_to_epoch "$1")" || return 1
  echo $(( ($(date +%s) - epoch) / 3600 ))
}

# ------------------------------------------------------------------ Kết quả

RESULT_IDS=()
RESULT_OK=()
RESULT_TITLES=()
RESULT_DETAILS=()
RESULT_FIXES=()

record() {
  RESULT_IDS+=("$1"); RESULT_OK+=("$2"); RESULT_TITLES+=("$3"); RESULT_DETAILS+=("$4"); RESULT_FIXES+=("${5:-}")
}

# ------------------------------------------------------------------ 8 mục kiểm

check_backup_key() {
  local recipient leaked
  recipient="$(read_env BACKUP_AGE_RECIPIENT)"
  if [ -z "$recipient" ]; then
    record backup_key 0 "Khoá sao lưu" "chưa có — bản sao lưu đang ở dạng rõ" "sudo ./scripts/backup-key.sh init"
    return
  fi
  if ! command -v age >/dev/null 2>&1 || ! crypto_valid_recipient "$recipient"; then
    record backup_key 0 "Khoá sao lưu" "BACKUP_AGE_RECIPIENT không hợp lệ (hoặc máy thiếu age)" \
      "sudo apt install -y age && sudo ./scripts/backup-key.sh rotate"
    return
  fi
  # Khoá giải mã — dạng rõ hay đã khoá mật khẩu — đều không được nằm trên máy chủ.
  # File identity chỉ vài trăm byte (khoá hậu lượng tử vài KB): giới hạn kích thước để không
  # quét qua các dump và kho tệp lớn.
  leaked="$( { find . "$BACKUP_DIR" -maxdepth 2 -type f -name 'backup-key-*.age' 2>/dev/null
               find . "$BACKUP_DIR" -maxdepth 2 -type f -size -64k \
                 -exec grep -lsI "^${AGE_SECRET_KEY_PREFIX}" {} + 2>/dev/null; } | sort -u | head -n3 | tr '\n' ' ')"
  if [ -n "$leaked" ]; then
    record backup_key 0 "Khoá sao lưu" "khoá GIẢI MÃ đang nằm trên máy chủ: $leaked" \
      "chép các file đó ra ngoài máy chủ rồi xoá khỏi máy chủ"
    return
  fi
  record backup_key 1 "Khoá sao lưu" "key-id $(crypto_key_id "$recipient"), không có khoá giải mã trên máy chủ"
}

check_last_backup() {
  local state="$BACKUP_DIR/.last-backup" ts status encrypted hours
  if [ ! -f "$state" ]; then
    record last_backup 0 "Bản sao lưu gần nhất" "chưa có lần sao lưu nào được ghi nhận" "sudo ./scripts/setup-backup.sh"
    return
  fi
  ts="$(state_field "$state" ts)"; status="$(state_field "$state" status)"; encrypted="$(state_field "$state" encrypted)"
  hours="$(age_in_hours "$ts" || echo 99999)"
  if [ "$status" != ok ]; then
    record last_backup 0 "Bản sao lưu gần nhất" "THẤT BẠI lúc $ts" \
      "xem /var/log/chat-backup.log rồi chạy: sudo ./scripts/backup-prod.sh"
  elif [ "$hours" -gt "$MAX_BACKUP_AGE_HOURS" ]; then
    record last_backup 0 "Bản sao lưu gần nhất" "đã $hours giờ chưa có bản mới (lần cuối $ts)" \
      "kiểm cron: crontab -l | grep backup-prod; chạy tay: sudo ./scripts/backup-prod.sh"
  elif [ "$encrypted" != 1 ]; then
    record last_backup 0 "Bản sao lưu gần nhất" "thành công lúc $ts nhưng Ở DẠNG RÕ" "sudo ./scripts/backup-key.sh init"
  else
    record last_backup 1 "Bản sao lưu gần nhất" "thành công, đã mã hoá, $hours giờ trước ($ts)"
  fi
}

check_offsite() {
  local destination
  destination="$(read_env BACKUP_RSYNC_DEST)"; [ -n "$destination" ] || destination="$(read_env BACKUP_RCLONE_DEST)"
  if [ -n "$destination" ]; then
    record offsite 1 "Bản sao ngoài máy chủ" "đồng bộ tới đích đã cấu hình"
  else
    record offsite 0 "Bản sao ngoài máy chủ" "chưa có — hỏng ổ là mất cả dữ liệu lẫn bản sao lưu" \
      "sudo ./scripts/setup-backup.sh --rsync-dest user@may-khac:/duong/dan/"
  fi
}

# Thiết bị chứa <đường dẫn> có tầng mã hoá (LUKS/dm-crypt) ở đâu đó phía dưới không.
path_on_encrypted_device() {
  local source
  source="$(findmnt -n -o SOURCE -T "$1" 2>/dev/null | sed 's/\[.*//')" || return 1
  [ -n "$source" ] && lsblk -s -n -o TYPE "$source" 2>/dev/null | grep -qx crypt
}

check_disk_encryption() {
  local fix="mã hoá ổ đĩa (LUKS) khi dựng máy — xem docs-app-chat/data-protection-ops.md mục Mã hoá ổ đĩa"
  if command -v findmnt >/dev/null 2>&1 && command -v lsblk >/dev/null 2>&1; then
    local docker_root not_encrypted=""
    docker_root="$(docker info -f '{{.DockerRootDir}}' 2>/dev/null || echo /var/lib/docker)"
    path_on_encrypted_device "$docker_root" || not_encrypted="$docker_root "
    [ -d "$BACKUP_DIR" ] && { path_on_encrypted_device "$BACKUP_DIR" || not_encrypted+="$BACKUP_DIR"; }
    if [ -z "$not_encrypted" ]; then
      record disk_encryption 1 "Mã hoá ổ đĩa" "dữ liệu Docker và thư mục sao lưu nằm trên ổ mã hoá"
    else
      record disk_encryption 0 "Mã hoá ổ đĩa" "không mã hoá: $not_encrypted" "$fix"
    fi
  elif command -v fdesetup >/dev/null 2>&1 && fdesetup status 2>/dev/null | grep -q "On"; then
    record disk_encryption 1 "Mã hoá ổ đĩa" "FileVault đang bật"
  else
    record disk_encryption 0 "Mã hoá ổ đĩa" "không xác định được (thiếu findmnt/lsblk)" "$fix"
  fi
}

# Hỏi chính MinIO: bucket có mã hoá mặc định không. Không gọi được Docker/MinIO thì tin .env.
bucket_encryption_confirmed() {
  local network user password bucket
  command -v docker >/dev/null 2>&1 || return 0
  network="$(read_env MINIO_NETWORK)"; : "${network:=app-chat_default}"
  user="$(read_env MINIO_ROOT_USER)"; password="$(read_env MINIO_ROOT_PASSWORD)"
  for bucket in "$(read_env MINIO_BUCKET)" "$(read_env APP_AVATAR_BUCKET)"; do
    [ -n "$bucket" ] || continue
    # shellcheck disable=SC2016  # $MC_USER/$MC_PASS mở rộng BÊN TRONG container
    MC_USER="$user" MC_PASS="$password" docker run --rm --network "$network" -e MC_USER -e MC_PASS \
      --entrypoint sh minio/mc -c 'mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null && mc encrypt info "local/$0"' \
      "$bucket" 2>/dev/null | grep -qi 'sse-s3' || return 1
  done
}

check_file_store_encryption() {
  local fix="sudo ./scripts/encrypt-file-store.sh"
  if [ -z "$(read_env MINIO_KMS_SECRET_KEY)" ]; then
    record file_store_encryption 0 "Kho tệp mã hoá khi lưu" "chưa có MINIO_KMS_SECRET_KEY" "$fix"
  elif [ "$(read_env MINIO_ENCRYPT_AT_REST)" != 1 ]; then
    record file_store_encryption 0 "Kho tệp mã hoá khi lưu" "chưa bật (MINIO_ENCRYPT_AT_REST khác 1)" "$fix"
  elif ! bucket_encryption_confirmed; then
    record file_store_encryption 0 "Kho tệp mã hoá khi lưu" "bucket chưa đặt mã hoá mặc định" "$fix"
  else
    record file_store_encryption 1 "Kho tệp mã hoá khi lưu" "bật, khoá đã cấu hình"
  fi
}

check_default_secrets() {
  local name value weak=""
  for name in $SECRET_VARS; do
    value="$(read_env "$name")"
    if [ -z "$value" ] || [ "${#value}" -lt "$MIN_SECRET_LENGTH" ] || [[ "$value" =~ $WEAK_SECRET_PATTERN ]]; then
      weak+="$name "
    fi
  done
  if [ -z "$weak" ]; then
    record default_secrets 1 "Bí mật mặc định" "mọi bí mật đã được thay, đủ dài"
  else
    record default_secrets 0 "Bí mật mặc định" "rỗng, ngắn hoặc là giá trị mẫu: $weak" \
      "đặt giá trị mới bằng 'openssl rand -hex 32' trong .env cho các biến trên rồi khởi động lại dịch vụ"
  fi
}

# Địa chỉ:cổng đang lắng nghe, mỗi dòng một mục. Linux: ss; macOS: netstat.
listening_addresses() {
  if command -v ss >/dev/null 2>&1; then
    ss -ltnH 2>/dev/null | awk '{ print $4 }'
  else
    netstat -an -p tcp 2>/dev/null | awk '$NF == "LISTEN" { addr = $4; sub(/\.[0-9]+$/, ":&", addr); sub(/:\./, ":", addr); print addr }'
  fi
}

check_admin_ports() {
  local exposed="" address port host
  while IFS= read -r address; do
    [ -n "$address" ] || continue
    port="${address##*:}"; host="${address%:*}"
    case " $ADMIN_PORTS " in *" $port "*) ;; *) continue ;; esac
    case "$host" in 127.*|"[::1]"|::1|localhost) continue ;; esac
    exposed+="$address "
  done < <(listening_addresses)
  if [ -z "$exposed" ]; then
    record admin_ports 1 "Cổng quản trị" "Postgres/Redis/MinIO chỉ lắng nghe nội bộ"
  else
    record admin_ports 0 "Cổng quản trị" "đang mở ra ngoài: $exposed" \
      "chỉ cho phép 127.0.0.1 trong docker-compose.prod.yml (ports: \"127.0.0.1:<cổng>:<cổng>\") rồi docker compose up -d"
  fi
}

check_full_drill() {
  local state="$BACKUP_DIR/.last-full-drill" ts days
  if [ ! -f "$state" ]; then
    record full_drill 0 "Diễn tập khôi phục đầy đủ" "chưa từng diễn tập với khoá giải mã" \
      "người giữ khoá chạy: sudo ./scripts/restore-prod.sh --key <file backup-key-*.age>"
    return
  fi
  ts="$(state_field "$state" ts)"
  days=$(( $(age_in_hours "$ts" || echo 999999) / 24 ))
  if [ "$days" -gt "$MAX_FULL_DRILL_AGE_DAYS" ]; then
    record full_drill 0 "Diễn tập khôi phục đầy đủ" "lần cuối cách đây $days ngày (quá $MAX_FULL_DRILL_AGE_DAYS)" \
      "người giữ khoá chạy: sudo ./scripts/restore-prod.sh --key <file backup-key-*.age>"
  else
    record full_drill 1 "Diễn tập khôi phục đầy đủ" "lần cuối $days ngày trước ($ts)"
  fi
}

# ------------------------------------------------------------------ In kết quả

json_string() {
  local value="$1"
  value="${value//\\/\\\\}"; value="${value//\"/\\\"}"
  printf '"%s"' "$value"
}

print_json() {
  local i passed="$1" total="$2" separator=""
  printf '{"passed":%d,"total":%d,"items":[' "$passed" "$total"
  for i in "${!RESULT_IDS[@]}"; do
    printf '%s{"id":"%s","ok":%s,"detail":%s,"fix":' "$separator" "${RESULT_IDS[$i]}" \
      "$([ "${RESULT_OK[$i]}" = 1 ] && echo true || echo false)" "$(json_string "${RESULT_DETAILS[$i]}")"
    if [ -n "${RESULT_FIXES[$i]}" ]; then json_string "${RESULT_FIXES[$i]}"; else printf 'null'; fi
    printf '}'
    separator=","
  done
  printf ']}\n'
}

print_table() {
  local i passed="$1" total="$2"
  echo "Kiểm tra bảo vệ dữ liệu — $(hostname) — $(date '+%Y-%m-%d %H:%M')"
  for i in "${!RESULT_IDS[@]}"; do
    if [ "${RESULT_OK[$i]}" = 1 ]; then
      printf '  ✓ %-28s %s\n' "${RESULT_TITLES[$i]}" "${RESULT_DETAILS[$i]}"
    else
      printf '  ✗ %-28s %s\n' "${RESULT_TITLES[$i]}" "${RESULT_DETAILS[$i]}"
      printf '      → %s\n' "${RESULT_FIXES[$i]}"
    fi
  done
  echo "Kết quả: $passed/$total Đạt"
}

check_backup_key
check_last_backup
check_offsite
check_disk_encryption
check_file_store_encryption
check_default_secrets
check_admin_ports
check_full_drill

total="${#RESULT_IDS[@]}"
passed=0
for ok in "${RESULT_OK[@]}"; do [ "$ok" = 1 ] && passed=$((passed + 1)); done

if [ "$OUTPUT_JSON" = 1 ]; then print_json "$passed" "$total"; else print_table "$passed" "$total"; fi
[ "$passed" -eq "$total" ]
