#!/usr/bin/env bash
# Backup dữ liệu production: Postgres (dump SQL nén) + MinIO (snapshot tăng dần của
# bucket attachments + avatars). Chạy trên VPS đang chạy docker-compose.prod.yml.
#
# Yêu cầu: docker, rsync (dùng cho snapshot hard-link — xem mục 2).
#
# Dùng:
#   ./scripts/backup-prod.sh [BACKUP_DIR]
# Mặc định BACKUP_DIR=./backups. Nên đặt cron hàng ngày, ví dụ:
#   0 3 * * *  cd /path/to/app-chat && ./scripts/backup-prod.sh >> /var/log/chat-backup.log 2>&1
#
# Khôi phục (tham khảo):
#   Postgres: gunzip -c pg_<ts>.sql.gz | docker exec -i app_chat_postgres_prod psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"
#   MinIO:    docker run --rm --network app-chat_default -v "$PWD/minio_<ts>:/data" minio/mc ... mirror /data local/<bucket>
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

# Gói mang đi: dồn cả ba thành phần của lần chạy này vào MỘT file .tar để chép sang máy
# khác rồi khôi phục bằng một lệnh. Không bật mặc định vì nó là bản sao thứ hai nằm cùng
# ổ — với kho tệp lớn thì đó là cách làm đầy đĩa. Bật bằng cờ --bundle hoặc BACKUP_BUNDLE=1.
BACKUP_BUNDLE="${BACKUP_BUNDLE:-$(read_env BACKUP_BUNDLE)}"; : "${BACKUP_BUNDLE:=0}"
case "${1:-}" in --bundle) BACKUP_BUNDLE=1; BACKUP_DIR="${2:-./backups}" ;; esac

# Snapshot MinIO dựng bằng rsync --link-dest — thiếu rsync thì mỗi bản backup lại là
# một bản sao đầy đủ, đúng thứ đang muốn tránh. Dừng hẳn thay vì âm thầm ăn hết đĩa.
command -v rsync >/dev/null 2>&1 || {
  echo "LỖI: cần rsync để chụp snapshot tăng dần. Cài: apt install -y rsync" >&2
  exit 1
}

mkdir -p "$BACKUP_DIR"
echo "==> [$(date)] Backup bắt đầu → $BACKUP_DIR (ts=$TS)"

# Backup lên đĩa gần đầy là cách nhanh nhất để làm đĩa đầy hẳn. Cảnh báo trước khi ghi.
if [ -x "$(dirname "$0")/check-disk-space.sh" ]; then
  "$(dirname "$0")/check-disk-space.sh" "$BACKUP_DIR" || true
fi

# 1. Postgres — pg_dump nén gzip.
echo "==> Dump Postgres ($POSTGRES_DB)..."
docker exec "$PG_CONTAINER" pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
  | gzip > "$BACKUP_DIR/pg_${TS}.sql.gz"
echo "    -> $BACKUP_DIR/pg_${TS}.sql.gz ($(du -h "$BACKUP_DIR/pg_${TS}.sql.gz" | cut -f1))"

# 2. MinIO — mirror tăng dần rồi chụp bản snapshot bằng hard-link.
#
# Cách cũ tạo một BẢN SAO ĐẦY ĐỦ mỗi lần chạy: giữ 14 ngày nghĩa là 14 × toàn bộ kho
# tệp đính kèm nằm trên cùng ổ đĩa với dữ liệu gốc. Chính backup trở thành thứ làm đầy
# đĩa trước cả media. Ở đây tách làm hai bước:
#   minio_live/    — bản mirror hiện hành, mc chỉ chuyển object thay đổi.
#   minio_<TS>/    — snapshot, dựng bằng rsync --link-dest nên file không đổi chỉ là
#                    hard-link tới snapshot trước (0 byte thêm). Vẫn đủ 14 điểm khôi
#                    phục, mỗi bản trông như một cây thư mục đầy đủ khi restore.
MINIO_ABS="$(cd "$BACKUP_DIR" && pwd)"
LIVE_DIR="$MINIO_ABS/minio_live"
echo "==> Mirror MinIO buckets ($MINIO_BUCKET, $APP_AVATAR_BUCKET)..."
mkdir -p "$LIVE_DIR"
docker run --rm --network "$MINIO_NETWORK" \
  -v "$LIVE_DIR:/backup" \
  --entrypoint sh minio/mc -c "
    mc alias set local http://minio:9000 '$MINIO_ROOT_USER' '$MINIO_ROOT_PASSWORD' >/dev/null &&
    mc mirror --overwrite --remove local/$MINIO_BUCKET /backup/$MINIO_BUCKET &&
    mc mirror --overwrite --remove local/$APP_AVATAR_BUCKET /backup/$APP_AVATAR_BUCKET
  "

echo "==> Chụp snapshot MinIO (hard-link từ bản gần nhất)..."
# Snapshot gần nhất để làm gốc hard-link. Không có (lần chạy đầu) thì rsync chép thật.
PREV_SNAPSHOT="$(find "$MINIO_ABS" -maxdepth 1 -type d -name 'minio_*' ! -name 'minio_live' \
  | sort | tail -n1)"
if [ -n "$PREV_SNAPSHOT" ]; then
  rsync -a --delete --link-dest="$PREV_SNAPSHOT" "$LIVE_DIR/" "$MINIO_ABS/minio_${TS}/"
else
  rsync -a --delete "$LIVE_DIR/" "$MINIO_ABS/minio_${TS}/"
fi
# du đếm mỗi inode một lần, nên số này là dung lượng THẬT của cả kho backup — phần
# hard-link dùng chung không bị cộng trùng.
echo "    -> $BACKUP_DIR/minio_${TS}/ (tổng backup trên đĩa: $(du -sh "$MINIO_ABS" | cut -f1))"

# 3. Sao lưu cấu hình (Environment, Docker Compose, Nginx, License, v.v.)
echo "==> Sao lưu các file cấu hình..."
tar -czf "$BACKUP_DIR/config_${TS}.tar.gz" \
  .env* docker-compose*.yml nginx*.conf license*.key firebase-service-account.json centrifugo-config/ livekit/ 2>/dev/null || true
echo "    -> $BACKUP_DIR/config_${TS}.tar.gz ($(du -h "$BACKUP_DIR/config_${TS}.tar.gz" | cut -f1))"

# 3b. Gói mang đi (tuỳ chọn) — một file duy nhất chứa đủ mọi thứ cần để dựng lại.
#
# Dùng tar KHÔNG nén: dump đã gzip, còn kho tệp phần lớn là ảnh/video đã nén sẵn. Nén
# lại chỉ tốn CPU mà gần như không giảm được byte nào.
#
# --dereference để hard-link của snapshot bung thành file thật trong gói. Gói to hơn,
# nhưng đổi lại nó tự đứng được một mình — đúng mục đích của việc mang đi.
if [ "$BACKUP_BUNDLE" = "1" ]; then
  echo "==> Đóng gói mang đi..."
  tar -cf "$BACKUP_DIR/full_${TS}.tar" --dereference -C "$BACKUP_DIR" \
    "pg_${TS}.sql.gz" "config_${TS}.tar.gz" "minio_${TS}"
  echo "    -> $BACKUP_DIR/full_${TS}.tar ($(du -h "$BACKUP_DIR/full_${TS}.tar" | cut -f1))"
  echo "    Khôi phục ở bất kỳ đâu: ./scripts/restore-prod.sh full_${TS}.tar"
fi

# 4. Dọn backup cũ hơn RETENTION_DAYS.
#
# Tuổi tính theo <TS> trong TÊN, không theo mtime. `rsync -a` chép mtime của minio_live/
# — chỉ đổi khi thêm/bớt bucket, tức đứng yên từ lần chạy đầu — sang minio_<TS>/. Dọn
# theo mtime vì thế xoá mọi snapshot ngay trong đêm tạo ra kể từ ngày thứ 15: restore
# chết "thiếu snapshot", lần sau mất gốc hard-link nên chép lại toàn bộ kho. Dùng một
# mốc chung cho mọi loại để pg_<TS> và minio_<TS> của cùng lần chạy còn/mất cùng nhau —
# restore cần đủ cặp.
prune_expired_backups() {
  local cutoff entry name ts
  # Lùi ngày: GNU date (VPS) dùng -d, BSD date (macOS) dùng -v.
  cutoff="$(date -d "-${RETENTION_DAYS} days" +%Y%m%d-%H%M%S 2>/dev/null \
    || date -v-"${RETENTION_DAYS}"d +%Y%m%d-%H%M%S)"
  for entry in "$BACKUP_DIR"/pg_*.sql.gz "$BACKUP_DIR"/config_*.tar.gz \
               "$BACKUP_DIR"/full_*.tar "$BACKUP_DIR"/minio_*; do
    [ -e "$entry" ] || continue   # pattern không khớp gì thì bash giữ nguyên chuỗi
    name="$(basename "$entry")"
    ts="${name#*_}"; ts="${ts%%.*}"
    # Bỏ qua mọi tên không mang <TS>. minio_live là bản mirror hiện hành, KHÔNG phải
    # snapshot — xoá nó là lần sau phải tải lại toàn bộ kho tệp từ MinIO.
    [[ "$ts" =~ ^[0-9]{8}-[0-9]{6}$ ]] || continue
    # Bản vừa tạo là gốc hard-link của lần sau; giữ kể cả khi RETENTION_DAYS=0.
    [ "$ts" = "$TS" ] && continue
    if [[ "$ts" < "$cutoff" ]]; then
      rm -rf "$entry"
    fi
  done
}

echo "==> Dọn backup cũ hơn ${RETENTION_DAYS} ngày..."
prune_expired_backups

# 5. Đồng bộ ngoại tuyến (Offsite Sync) - Nếu được cấu hình
if [ -n "${BACKUP_RSYNC_DEST:-}" ]; then
  echo "==> Đồng bộ qua rsync tới ${BACKUP_RSYNC_DEST}..."
  # Ví dụ: BACKUP_RSYNC_DEST="user@remote_host:/path/to/remote_backup/"
  # -H BẮT BUỘC: các snapshot dùng chung inode qua hard-link. Thiếu -H thì bên nhận
  # bung mỗi snapshot thành một bản sao đầy đủ — đúng vấn đề vừa sửa, chỉ là ở máy khác.
  rsync -aHvz --delete "$BACKUP_DIR/" "${BACKUP_RSYNC_DEST}"
fi

if [ -n "${BACKUP_RCLONE_DEST:-}" ]; then
  echo "==> Đồng bộ qua rclone tới ${BACKUP_RCLONE_DEST}..."
  # rclone KHÔNG hiểu hard-link: mỗi snapshot sẽ lên object storage thành một bản đầy
  # đủ. Chấp nhận được vì đó là dung lượng thuê ngoài, nhưng nếu tính tiền theo GB thì
  # nên hạ BACKUP_RETENTION_DAYS hoặc chỉ đồng bộ minio_live + các dump Postgres.
  # Ví dụ: BACKUP_RCLONE_DEST="remote:bucket_name/app-chat-backups/"
  rclone sync "$BACKUP_DIR/" "${BACKUP_RCLONE_DEST}"
fi

echo "==> [$(date)] Backup hoàn tất."
