#!/usr/bin/env bash
# Backup dữ liệu production: Postgres (dump SQL nén) + MinIO (snapshot tăng dần của
# bucket attachments + avatars). Chạy trên VPS đang chạy docker-compose.prod.yml.
#
# Yêu cầu: docker, rsync (dùng cho snapshot hard-link — xem mục 2); age khi đã cấu hình khoá.
#
# MÃ HOÁ (feature 048): khi .env có BACKUP_AGE_RECIPIENT (tạo bằng scripts/backup-key.sh init),
# mọi thành phần được mã hoá TRƯỚC khi chạm đĩa và chỉ bản mã hoá được đồng bộ ra ngoài. Máy
# chủ chỉ giữ khoá công khai: mã hoá được nhưng không mở được — kể cả kẻ chiếm được máy chủ
# cũng không đọc được các bản sao lưu cũ. Bố cục: specs/048-at-rest-protection/data-model.md.
# Chưa có khoá thì sao lưu dạng rõ như cũ và cảnh báo MỖI lần chạy.
#
# Dùng:
#   ./scripts/backup-prod.sh [BACKUP_DIR]
# Mặc định BACKUP_DIR=./backups. Nên đặt cron hàng ngày, ví dụ:
#   0 3 * * *  cd /path/to/app-chat && ./scripts/backup-prod.sh >> /var/log/chat-backup.log 2>&1
#
# Khôi phục: ./scripts/restore-prod.sh (xem --help của script đó).
set -euo pipefail

BACKUP_DIR="${1:-./backups}"
TS="$(date +%Y%m%d-%H%M%S)"

# Đọc một biến từ .env mà KHÔNG `source` nó. Docker Compose đọc .env theo kiểu
# key=value nên các giá trị cron trong đó không đặt trong nháy (APP_AVATAR_GC_CRON=0 0
# * * * *). Shell thì hiểu dòng đó là lệnh `0` và với `set -e` cả script chết ngay tại
# chỗ nạp — backup không bao giờ chạy. Chỉ lấy đúng những khoá cần, không thực thi gì.
read_env() {
    local key="$1"
    [ -f .env ] || return 0
    sed -n "s/^[[:space:]]*${key}=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

# Biến môi trường truyền vào có quyền cao hơn .env (tiện khi chạy tay/khôi phục).
POSTGRES_USER="${POSTGRES_USER:-$(read_env POSTGRES_USER)}"; : "${POSTGRES_USER:=chat}"
POSTGRES_DB="${POSTGRES_DB:-$(read_env POSTGRES_DB)}"; : "${POSTGRES_DB:=chat}"
MINIO_ROOT_USER="${MINIO_ROOT_USER:-$(read_env MINIO_ROOT_USER)}"; : "${MINIO_ROOT_USER:=minioadmin}"
MINIO_ROOT_PASSWORD="${MINIO_ROOT_PASSWORD:-$(read_env MINIO_ROOT_PASSWORD)}"; : "${MINIO_ROOT_PASSWORD:=minioadmin}"
MINIO_BUCKET="${MINIO_BUCKET:-$(read_env MINIO_BUCKET)}"; : "${MINIO_BUCKET:=chat-attachments}"
APP_AVATAR_BUCKET="${APP_AVATAR_BUCKET:-$(read_env APP_AVATAR_BUCKET)}"; : "${APP_AVATAR_BUCKET:=avatars}"
BACKUP_RSYNC_DEST="${BACKUP_RSYNC_DEST:-$(read_env BACKUP_RSYNC_DEST)}"
BACKUP_RCLONE_DEST="${BACKUP_RCLONE_DEST:-$(read_env BACKUP_RCLONE_DEST)}"
# Giữ backup trong RETENTION_DAYS ngày rồi tự dọn.
RETENTION_DAYS="${BACKUP_RETENTION_DAYS:-$(read_env BACKUP_RETENTION_DAYS)}"; : "${RETENTION_DAYS:=14}"
case "$RETENTION_DAYS" in
  *[!0-9]*) echo "LỖI: BACKUP_RETENTION_DAYS phải là số ngày, đang là '$RETENTION_DAYS'." >&2; exit 1 ;;
esac

# Tên container/mạng đọc từ .env: cron chạy không có biến môi trường nào, nên nếu chỉ
# hardcode mặc định thì mọi bản cài đặt tên khác sẽ backup hỏng trong im lặng.
# setup-backup.sh tự dò và ghi hai khoá này vào .env.
PG_CONTAINER="${PG_CONTAINER:-$(read_env PG_CONTAINER)}"; : "${PG_CONTAINER:=app_chat_postgres_prod}"
MINIO_NETWORK="${MINIO_NETWORK:-$(read_env MINIO_NETWORK)}"; : "${MINIO_NETWORK:=app-chat_default}"

# Gói mang đi: dồn cả các thành phần của lần chạy này vào MỘT file .tar để chép sang máy
# khác rồi khôi phục bằng một lệnh. Không bật mặc định vì nó là bản sao thứ hai nằm cùng
# ổ — với kho tệp lớn thì đó là cách làm đầy đĩa. Bật bằng cờ --bundle hoặc BACKUP_BUNDLE=1.
BACKUP_BUNDLE="${BACKUP_BUNDLE:-$(read_env BACKUP_BUNDLE)}"; : "${BACKUP_BUNDLE:=0}"
case "${1:-}" in --bundle) BACKUP_BUNDLE=1; BACKUP_DIR="${2:-./backups}" ;; esac

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/backup-crypto.sh
source "$SCRIPT_DIR/lib/backup-crypto.sh"
# shellcheck source=lib/mc-helper.sh
source "$SCRIPT_DIR/lib/mc-helper.sh"

BACKUP_AGE_RECIPIENT="${BACKUP_AGE_RECIPIENT:-$(read_env BACKUP_AGE_RECIPIENT)}"
ENCRYPTED=0
[ -n "$BACKUP_AGE_RECIPIENT" ] && ENCRYPTED=1
KEY_ID=""

# Snapshot MinIO dựng bằng rsync --link-dest — thiếu rsync thì mỗi bản backup lại là
# một bản sao đầy đủ, đúng thứ đang muốn tránh. Dừng hẳn thay vì âm thầm ăn hết đĩa.
command -v rsync >/dev/null 2>&1 || {
  echo "LỖI: cần rsync để chụp snapshot tăng dần. Cài: apt install -y rsync" >&2
  exit 1
}

mkdir -p "$BACKUP_DIR"
BACKUP_ABS="$(cd "$BACKUP_DIR" && pwd)"

send_alert() {
  "$SCRIPT_DIR/send-alert.sh" "$1" "${2:-}" >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------- Khoá chạy, trạng thái

# Hai lần sao lưu chồng nhau (cron + chạy tay) sẽ cùng ghi vào minioenc_live và làm hỏng
# chỉ mục của nhau. mkdir là thao tác nguyên tử trên mọi hệ điều hành, khác với flock (không
# có trên macOS). Khoá của tiến trình đã chết (kill -9, mất điện) thì lấy lại.
LOCK_DIR="$BACKUP_ABS/.backup.lock"
acquire_run_lock() {
  if mkdir "$LOCK_DIR" 2>/dev/null; then
    echo $$ > "$LOCK_DIR/pid"
    return 0
  fi
  local holder
  holder="$(cat "$LOCK_DIR/pid" 2>/dev/null || true)"
  if [ -n "$holder" ] && kill -0 "$holder" 2>/dev/null; then
    return 1
  fi
  rm -rf "${LOCK_DIR:?}"
  mkdir "$LOCK_DIR" && echo $$ > "$LOCK_DIR/pid"
}

if ! acquire_run_lock; then
  echo "==> Đang có một lần sao lưu khác chạy (pid $(cat "$LOCK_DIR/pid" 2>/dev/null)). Bỏ qua lần này."
  exit 0
fi

BACKUP_COMPLETED=0
write_last_backup_status() {
  printf 'ts=%s status=%s encrypted=%s key_id=%s\n' \
    "$TS" "$1" "$ENCRYPTED" "$KEY_ID" > "$BACKUP_ABS/.last-backup"
}

# Mọi lối thoát đi qua đây. Thất bại thì: không để lại mảnh dở dang (*.partial — đã mã hoá
# nhưng không đầy đủ; khôi phục nhầm còn tệ hơn không có), ghi trạng thái, báo người vận hành.
on_backup_exit() {
  local exit_code=$?
  mc_helper_stop
  if [ "$BACKUP_COMPLETED" -ne 1 ]; then
    find "$BACKUP_ABS" -maxdepth 1 -name "*_${TS}*.partial" -exec rm -rf {} + 2>/dev/null || true
    write_last_backup_status failed
    send_alert "Sao lưu THẤT BẠI ($TS)" \
      "Xem /var/log/chat-backup.log trên máy chủ $(hostname). Mã thoát: $exit_code."
  fi
  rm -rf "${LOCK_DIR:?}"
}
trap on_backup_exit EXIT

echo "==> [$(date)] Backup bắt đầu → $BACKUP_DIR (ts=$TS, $([ "$ENCRYPTED" = 1 ] && echo 'MÃ HOÁ' || echo 'DẠNG RÕ'))"

# Kiểm khoá TRƯỚC khi ghi bất kỳ thứ gì: khoá sai định dạng phải lộ ra ở byte đầu tiên, không
# phải sau khi đã dump xong cả database.
if [ "$ENCRYPTED" = 1 ]; then
  crypto_require_age
  if ! crypto_valid_recipient "$BACKUP_AGE_RECIPIENT"; then
    echo "LỖI: BACKUP_AGE_RECIPIENT trong .env không phải khoá age hợp lệ (age1…). Xem: ./scripts/backup-key.sh status" >&2
    exit 1
  fi
  KEY_ID="$(crypto_key_id "$BACKUP_AGE_RECIPIENT")"
  echo "    Khoá sao lưu: key-id $KEY_ID"
fi

# Backup lên đĩa gần đầy là cách nhanh nhất để làm đĩa đầy hẳn. Cảnh báo trước khi ghi.
if [ -x "$SCRIPT_DIR/check-disk-space.sh" ]; then
  "$SCRIPT_DIR/check-disk-space.sh" "$BACKUP_DIR" || true
fi

CONFIG_FILES=(.env* docker-compose*.yml nginx*.conf license*.key firebase-service-account.json centrifugo-config livekit)

# Chỉ những file cấu hình thật sự có mặt — tar dừng với lỗi nếu gặp tên không tồn tại.
existing_config_files() {
  local candidate
  for candidate in "${CONFIG_FILES[@]}"; do
    if [ -e "$candidate" ]; then printf '%s\n' "$candidate"; fi
  done
}

# Snapshot <prefix>_<TS>/ của thư mục <source>, hard-link tới snapshot gần nhất cùng tiền tố:
# file không đổi chỉ là hard-link (0 byte thêm). Lần chạy đầu thì rsync chép thật.
snapshot_with_hard_links() {
  local source="$1" prefix="$2"
  local target="$BACKUP_ABS/${prefix}_${TS}"
  local previous
  previous="$(find "$BACKUP_ABS" -maxdepth 1 -type d -name "${prefix}_*" \
    ! -name "${prefix}_live" ! -name '*.partial' | sort | tail -n1)"
  local link_dest=()
  if [ -n "$previous" ]; then link_dest=(--link-dest="$previous"); fi
  rsync -a --delete --exclude '*.partial' --exclude '.index' ${link_dest[@]+"${link_dest[@]}"} \
    "$source/" "$target.partial/"
  mv "$target.partial" "$target"
}

# Gói mang đi: dồn các thành phần của lần chạy này vào MỘT file .tar để chép sang máy khác
# rồi khôi phục bằng một lệnh.
#
# tar KHÔNG nén: dump đã gzip (hoặc đã mã hoá), kho tệp phần lớn là ảnh/video đã nén sẵn.
# --dereference để hard-link của snapshot bung thành file thật trong gói — gói tự đứng được.
bundle_components() {
  echo "==> Đóng gói mang đi..."
  tar -cf "$BACKUP_DIR/full_${TS}.tar.partial" --dereference -C "$BACKUP_DIR" "$@"
  mv "$BACKUP_DIR/full_${TS}.tar.partial" "$BACKUP_DIR/full_${TS}.tar"
  echo "    -> $BACKUP_DIR/full_${TS}.tar ($(du -h "$BACKUP_DIR/full_${TS}.tar" | cut -f1))"
  echo "    Khôi phục ở bất kỳ đâu: ./scripts/restore-prod.sh full_${TS}.tar"
}

# ---------------------------------------------------------------- Dạng rõ (chưa có khoá)

backup_plain() {
  # 1. Postgres — pg_dump nén gzip.
  echo "==> Dump Postgres ($POSTGRES_DB)..."
  docker exec "$PG_CONTAINER" pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
    | gzip > "$BACKUP_DIR/pg_${TS}.sql.gz"
  echo "    -> $BACKUP_DIR/pg_${TS}.sql.gz ($(du -h "$BACKUP_DIR/pg_${TS}.sql.gz" | cut -f1))"

  # 2. MinIO — mirror tăng dần rồi chụp snapshot bằng hard-link.
  #
  # Cách cũ tạo một BẢN SAO ĐẦY ĐỦ mỗi lần chạy: giữ 14 ngày nghĩa là 14 × toàn bộ kho
  # tệp đính kèm nằm trên cùng ổ đĩa với dữ liệu gốc. Ở đây tách làm hai bước:
  #   minio_live/    — bản mirror hiện hành, mc chỉ chuyển object thay đổi.
  #   minio_<TS>/    — snapshot hard-link (snapshot_with_hard_links).
  local live_dir="$BACKUP_ABS/minio_live"
  echo "==> Mirror MinIO buckets ($MINIO_BUCKET, $APP_AVATAR_BUCKET)..."
  mkdir -p "$live_dir"
  # shellcheck disable=SC2016  # $MC_USER/$MC_PASS mở rộng BÊN TRONG container
  docker run --rm --network "$MINIO_NETWORK" \
    -v "$live_dir:/backup" \
    -e MC_USER="$MINIO_ROOT_USER" -e MC_PASS="$MINIO_ROOT_PASSWORD" \
    --entrypoint sh minio/mc -c '
      mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null &&
      mc mirror --overwrite --remove "local/$1" "/backup/$1" &&
      mc mirror --overwrite --remove "local/$2" "/backup/$2"
    ' mirror "$MINIO_BUCKET" "$APP_AVATAR_BUCKET"

  echo "==> Chụp snapshot MinIO (hard-link từ bản gần nhất)..."
  snapshot_with_hard_links "$live_dir" "minio"
  # du đếm mỗi inode một lần, nên số này là dung lượng THẬT của cả kho backup.
  echo "    -> $BACKUP_DIR/minio_${TS}/ (tổng backup trên đĩa: $(du -sh "$BACKUP_ABS" | cut -f1))"

  # 3. Cấu hình (Environment, Docker Compose, Nginx, License, v.v.)
  echo "==> Sao lưu các file cấu hình..."
  existing_config_files | tar -czf "$BACKUP_DIR/config_${TS}.tar.gz" -T -
  echo "    -> $BACKUP_DIR/config_${TS}.tar.gz ($(du -h "$BACKUP_DIR/config_${TS}.tar.gz" | cut -f1))"

  if [ "$BACKUP_BUNDLE" = "1" ]; then
    bundle_components "pg_${TS}.sql.gz" "config_${TS}.tar.gz" "minio_${TS}"
  fi

  send_alert "Bản sao lưu CHƯA được mã hoá ($TS)" \
    "Ai lấy được thư mục sao lưu là đọc được toàn bộ tin nhắn và tệp. Tạo khoá: sudo ./scripts/backup-key.sh init"
  echo "!!  CẢNH BÁO: bản sao lưu này KHÔNG được mã hoá. Tạo khoá: sudo ./scripts/backup-key.sh init"
}

# ---------------------------------------------------------------- Mã hoá (feature 048)

encrypt_to() {
  age -r "$BACKUP_AGE_RECIPIENT" -o "$1"
}

backup_postgres_encrypted() {
  echo "==> Dump Postgres ($POSTGRES_DB) → mã hoá..."
  # Đi thẳng qua ống: không bước nào ghi bản dạng rõ xuống đĩa.
  docker exec "$PG_CONTAINER" pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
    | gzip | encrypt_to "$BACKUP_DIR/pg_${TS}.sql.gz.age.partial"
  mv "$BACKUP_DIR/pg_${TS}.sql.gz.age.partial" "$BACKUP_DIR/pg_${TS}.sql.gz.age"
  echo "    -> pg_${TS}.sql.gz.age ($(du -h "$BACKUP_DIR/pg_${TS}.sql.gz.age" | cut -f1))"
}

backup_config_encrypted() {
  echo "==> Sao lưu cấu hình và bí mật → mã hoá..."
  existing_config_files | tar -cz -T - | encrypt_to "$BACKUP_DIR/config_${TS}.tar.gz.age.partial"
  mv "$BACKUP_DIR/config_${TS}.tar.gz.age.partial" "$BACKUP_DIR/config_${TS}.tar.gz.age"
  echo "    -> config_${TS}.tar.gz.age"
}

# Mirror tăng dần đã mã hoá TỪNG object (research R2): chỉ object mới hoặc đổi etag mới được
# mã hoá lại, nên snapshot hard-link vẫn giữ được lợi ích cũ (FR-007). Chỉ mục
# .index/<bucket>.tsv: objectKey, etag, sha256 và kích thước của file .age.
ENC_LIVE=""
mirror_bucket_encrypted() {
  local bucket="$1"
  local bucket_dir="${ENC_LIVE:?}/${bucket:?}"
  local index="$ENC_LIVE/.index/$bucket.tsv"
  local work
  work="$(mktemp -d)"
  touch "$index"

  mc_helper_list_objects "$bucket" > "$work/current.tsv"
  cut -f1,2 "$index" | LC_ALL=C sort > "$work/indexed.tsv"
  LC_ALL=C comm -23 "$work/current.tsv" "$work/indexed.tsv" > "$work/to-encrypt.tsv"
  LC_ALL=C comm -12 "$work/current.tsv" "$work/indexed.tsv" | cut -f1 > "$work/unchanged-keys.txt"
  LC_ALL=C comm -23 <(cut -f1 "$work/indexed.tsv") <(cut -f1 "$work/current.tsv") > "$work/removed-keys.txt"
  : > "$work/new-entries.tsv"

  local total done_count=0 key etag target
  total="$(wc -l < "$work/to-encrypt.tsv" | tr -d '[:space:]')"
  echo "    $bucket: $total object mới/đổi, $(wc -l < "$work/removed-keys.txt" | tr -d '[:space:]') đã xoá khỏi kho"

  while IFS=$'\t' read -r key etag; do
    target="$bucket_dir/$key.age"
    mkdir -p "$(dirname "$target")"
    # .partial rồi mv: file mới mang inode mới, snapshot cũ đang hard-link tới bản trước
    # không bị sửa theo.
    if ! mc_helper cat "local/$bucket/$key" | encrypt_to "$target.partial"; then
      # Người dùng xoá tệp đúng lúc đang sao lưu: bỏ qua, không đưa vào chỉ mục. Nếu object
      # vẫn còn (lỗi mạng thoáng qua) thì lần sau tự mã hoá lại.
      # Bỏ luôn bản mã hoá cũ của key đó: nó không còn trong chỉ mục, để lại là manifest lệch.
      rm -f -- "$target.partial" "$target"
      echo "      ! bỏ qua $bucket/$key — không đọc được (vừa bị xoá?)"
      continue
    fi
    mv "$target.partial" "$target"
    printf '%s\t%s\t%s\t%s\n' "$key" "$etag" "$(crypto_sha256_file "$target")" \
      "$(crypto_file_size "$target")" >> "$work/new-entries.tsv"
    done_count=$((done_count + 1))
    if [ $((done_count % 500)) -eq 0 ]; then
      echo "      … $done_count/$total"
    fi
  done < "$work/to-encrypt.tsv"

  while IFS= read -r key; do
    if [ -n "$key" ]; then rm -f -- "$bucket_dir/$key.age"; fi
  done < "$work/removed-keys.txt"

  {
    LC_ALL=C join -t $'\t' "$work/unchanged-keys.txt" <(LC_ALL=C sort "$index")
    cat "$work/new-entries.tsv"
  } | LC_ALL=C sort > "$index.partial"
  mv "$index.partial" "$index"
  rm -r -- "${work:?}"
}

backup_file_store_encrypted() {
  echo "==> Kho tệp ($MINIO_BUCKET, $APP_AVATAR_BUCKET) → mã hoá từng object..."
  ENC_LIVE="$BACKUP_ABS/minioenc_live"
  mkdir -p "$ENC_LIVE/.index"
  mc_helper_start
  mirror_bucket_encrypted "$MINIO_BUCKET"
  mirror_bucket_encrypted "$APP_AVATAR_BUCKET"
  mc_helper_stop
  snapshot_with_hard_links "$ENC_LIVE" "minioenc"
  echo "    -> minioenc_${TS}/ (tổng backup trên đĩa: $(du -sh "$BACKUP_ABS" | cut -f1))"
}

# Bản dạng rõ từ trước khi bật mã hoá vẫn nằm đó cho tới khi hết hạn lưu giữ. Không tự xoá
# (người vận hành phải quyết), nhưng nhắc mỗi lần để không ai quên.
warn_leftover_plaintext() {
  local count
  count="$(find "$BACKUP_ABS" -maxdepth 1 \( -name 'pg_*.sql.gz' -o -name 'config_*.tar.gz' \
    -o -name 'minio_*' \) | wc -l | tr -d '[:space:]')"
  if [ "$count" -gt 0 ]; then
    echo "!!  Còn $count bản sao lưu DẠNG RÕ từ trước khi bật mã hoá (và có thể cả ở đích đồng bộ)."
    echo "    Xem và xoá: sudo ./scripts/backup-key.sh purge-plaintext"
  fi
}

backup_encrypted() {
  backup_postgres_encrypted
  backup_file_store_encrypted
  backup_config_encrypted

  echo "==> Ghi manifest và kiểm nhanh..."
  crypto_manifest_write "$BACKUP_ABS" "$TS" "$KEY_ID" "$ENC_LIVE/.index" "$MINIO_BUCKET" "$APP_AVATAR_BUCKET"
  crypto_manifest_verify "$BACKUP_ABS" "$TS" quick
  echo "    ✓ manifest_${TS}.txt khớp"

  if [ "$BACKUP_BUNDLE" = "1" ]; then
    bundle_components "pg_${TS}.sql.gz.age" "config_${TS}.tar.gz.age" "minioenc_${TS}" "manifest_${TS}.txt"
  fi
  warn_leftover_plaintext
}

if [ "$ENCRYPTED" = 1 ]; then
  backup_encrypted
else
  backup_plain
fi

# 4. Dọn backup cũ hơn RETENTION_DAYS.
#
# Tuổi tính theo <TS> trong TÊN, không theo mtime. `rsync -a` chép mtime của thư mục live
# — chỉ đổi khi thêm/bớt bucket — sang snapshot. Dọn theo mtime vì thế xoá mọi snapshot ngay
# trong đêm tạo ra kể từ ngày thứ 15. Dùng một mốc chung cho mọi loại để các thành phần của
# cùng lần chạy còn/mất cùng nhau — restore cần đủ bộ.
prune_expired_backups() {
  local cutoff entry name ts
  # Lùi ngày: GNU date (VPS) dùng -d, BSD date (macOS) dùng -v.
  cutoff="$(date -d "-${RETENTION_DAYS} days" +%Y%m%d-%H%M%S 2>/dev/null \
    || date -v-"${RETENTION_DAYS}"d +%Y%m%d-%H%M%S)"
  for entry in "$BACKUP_ABS"/pg_*.sql.gz "$BACKUP_ABS"/config_*.tar.gz \
               "$BACKUP_ABS"/full_*.tar "$BACKUP_ABS"/minio_* \
               "$BACKUP_ABS"/pg_*.sql.gz.age "$BACKUP_ABS"/config_*.tar.gz.age \
               "$BACKUP_ABS"/manifest_*.txt "$BACKUP_ABS"/minioenc_*; do
    [ -e "$entry" ] || continue   # pattern không khớp gì thì bash giữ nguyên chuỗi
    name="$(basename "$entry")"
    ts="${name#*_}"; ts="${ts%%.*}"
    # Bỏ qua mọi tên không mang <TS>. minio_live / minioenc_live là bản mirror hiện hành,
    # KHÔNG phải snapshot — xoá nó là lần sau phải tải (và mã hoá) lại toàn bộ kho tệp.
    [[ "$ts" =~ ^[0-9]{8}-[0-9]{6}$ ]] || continue
    # Bản vừa tạo là gốc hard-link của lần sau; giữ kể cả khi RETENTION_DAYS=0.
    [ "$ts" = "$TS" ] && continue
    if [[ "$ts" < "$cutoff" ]]; then
      rm -rf -- "${BACKUP_ABS:?}/${name:?}"
    fi
  done
}

echo "==> Dọn backup cũ hơn ${RETENTION_DAYS} ngày..."
prune_expired_backups

# 5. Đồng bộ ngoại tuyến (Offsite Sync) - Nếu được cấu hình
#
# Ở chế độ mã hoá CHỈ thành phần mã hoá rời máy chủ (FR-002): bản mirror hiện hành, bản dạng
# rõ cũ và file trạng thái ở lại. Không dùng --delete-excluded — bản cũ ở đích không bị tự xoá
# sau lưng người vận hành (purge-plaintext in hướng dẫn xoá ở đó).
rsync_filters=()
rclone_filters=()
if [ "$ENCRYPTED" = 1 ]; then
  # Gói full_<TS>.tar chỉ được đi khi có manifest cùng <TS> — tức là gói của bản mã hoá. Gói
  # tạo trước khi bật mã hoá trùng mẫu tên nhưng ở dạng rõ, nên không dùng ký tự đại diện.
  for bundle in "$BACKUP_ABS"/full_*.tar; do
    [ -e "$bundle" ] || continue
    bundle_ts="$(basename "$bundle" .tar)"; bundle_ts="${bundle_ts#full_}"
    if [ -f "$BACKUP_ABS/manifest_${bundle_ts}.txt" ]; then
      rsync_filters+=(--include="/full_${bundle_ts}.tar")
      rclone_filters+=(--filter "+ /full_${bundle_ts}.tar")
    fi
  done
  rsync_filters+=(
    --include='/pg_*.sql.gz.age' --include='/config_*.tar.gz.age' --include='/manifest_*.txt'
    --include='/key-history.log'
    --exclude='/minioenc_live/' --exclude='*.partial' --include='/minioenc_*/' --include='/minioenc_*/**'
    --exclude='*'
  )
  rclone_filters+=(
    --filter '+ /pg_*.sql.gz.age' --filter '+ /config_*.tar.gz.age' --filter '+ /manifest_*.txt'
    --filter '+ /key-history.log'
    --filter '- /minioenc_live/**' --filter '- *.partial' --filter '+ /minioenc_*/**' --filter '- *'
  )
fi

if [ -n "${BACKUP_RSYNC_DEST:-}" ]; then
  echo "==> Đồng bộ qua rsync tới ${BACKUP_RSYNC_DEST}..."
  # Ví dụ: BACKUP_RSYNC_DEST="user@remote_host:/path/to/remote_backup/"
  # -H BẮT BUỘC: các snapshot dùng chung inode qua hard-link. Thiếu -H thì bên nhận
  # bung mỗi snapshot thành một bản sao đầy đủ — đúng vấn đề vừa sửa, chỉ là ở máy khác.
  if ! rsync -aHvz --delete ${rsync_filters[@]+"${rsync_filters[@]}"} "$BACKUP_DIR/" "${BACKUP_RSYNC_DEST}"; then
    # Bản đã mã hoá vẫn nằm trên máy chủ; lần sau đồng bộ tiếp. Báo, nhưng không tính cả lần
    # sao lưu là thất bại.
    send_alert "Đồng bộ sao lưu ra ngoài THẤT BẠI ($TS)" \
      "Bản sao lưu vẫn nằm trên máy chủ. Kiểm tra kết nối tới ${BACKUP_RSYNC_DEST}."
  fi
fi

if [ -n "${BACKUP_RCLONE_DEST:-}" ]; then
  echo "==> Đồng bộ qua rclone tới ${BACKUP_RCLONE_DEST}..."
  # rclone KHÔNG hiểu hard-link: mỗi snapshot sẽ lên object storage thành một bản đầy
  # đủ. Chấp nhận được vì đó là dung lượng thuê ngoài, nhưng nếu tính tiền theo GB thì
  # nên hạ BACKUP_RETENTION_DAYS.
  # Ví dụ: BACKUP_RCLONE_DEST="remote:bucket_name/app-chat-backups/"
  if ! rclone sync ${rclone_filters[@]+"${rclone_filters[@]}"} "$BACKUP_DIR/" "${BACKUP_RCLONE_DEST}"; then
    send_alert "Đồng bộ sao lưu ra ngoài THẤT BẠI ($TS)" \
      "Bản sao lưu vẫn nằm trên máy chủ. Kiểm tra rclone tới ${BACKUP_RCLONE_DEST}."
  fi
fi

BACKUP_COMPLETED=1
write_last_backup_status ok
echo "==> [$(date)] Backup hoàn tất."
