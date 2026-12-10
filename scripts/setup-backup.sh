#!/usr/bin/env bash
# Cài đặt sao lưu tự động — CHẠY MỘT LẦN trên máy chủ, sau đó không phải đụng lại.
#
# Script này thay cho việc gõ tay một chuỗi lệnh mà không ai nhớ nổi: cài rsync, dò tên
# container, điền biến vào .env, đặt cron, chạy thử, diễn tập khôi phục. Chạy lại nhiều
# lần cũng an toàn — nó chỉ sửa những gì chưa đúng, không ghi đè giá trị bạn đã đặt.
#
# Dùng:
#   sudo ./scripts/setup-backup.sh
#   sudo ./scripts/setup-backup.sh --retention 3 --webhook https://... --rsync-dest user@nas:/backup/
#   sudo ./scripts/setup-backup.sh --bundle        # mỗi lần backup tạo thêm 1 file mang đi
#
# Cờ (bỏ qua cờ nào thì giữ nguyên giá trị đang có trong .env):
#   --retention N       Giữ backup N ngày. Ổ dưới 100GB nên đặt 3.
#   --rsync-dest ĐÍCH   Đẩy backup sang máy/NAS khác, vd user@192.168.1.50:/volume1/backup/
#   --webhook URL       Nơi nhận mọi cảnh báo: đĩa đầy, Postgres, dịch vụ sập (Slack / Google Chat / Discord).
#   --bundle            Mỗi lần backup gói thêm một file full_<ts>.tar mang đi được.
#   --no-test           Bỏ qua bước chạy thử và diễn tập ở cuối (không khuyến khích).
set -euo pipefail

RETENTION=""; RSYNC_DEST=""; WEBHOOK=""; BUNDLE=""; RUN_TEST=1

while [ $# -gt 0 ]; do
  case "$1" in
    --retention)  RETENTION="$2"; shift 2 ;;
    --rsync-dest) RSYNC_DEST="$2"; shift 2 ;;
    --webhook)    WEBHOOK="$2"; shift 2 ;;
    --bundle)     BUNDLE=1; shift ;;
    --no-test)    RUN_TEST=0; shift ;;
    -h|--help)    sed -n '2,24p' "$0"; exit 0 ;;
    *) echo "Không hiểu tham số '$1'. Xem --help." >&2; exit 1 ;;
  esac
done

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
ok()   { echo -e "${GREEN}  ✓${NC} $*"; }
warn() { echo -e "${YELLOW}  !${NC} $*"; }
die()  { echo -e "${RED}LỖI:${NC} $*" >&2; exit 1; }
step() { echo; echo "── $* ──"; }

# ---------------------------------------------------------------- 1. Môi trường

step "1/7  Kiểm tra môi trường"

docker ps >/dev/null 2>&1 || die "không chạy được 'docker ps'. Chạy lại bằng sudo."
ok "Docker dùng được"

# Chạy từ thư mục deploy — mọi script đọc .env theo đường dẫn tương đối.
if [ ! -f .env ]; then
  [ -f /opt/app-chat/.env ] && cd /opt/app-chat || die "không thấy .env. Hãy 'cd' vào thư mục cài đặt trước."
fi
DEPLOY_DIR="$(pwd)"
ok "Thư mục cài đặt: $DEPLOY_DIR"

# rsync là bắt buộc: thiếu nó thì mỗi bản backup MinIO là một bản sao đầy đủ, và chính
# backup trở thành thứ làm đầy đĩa.
if ! command -v rsync >/dev/null 2>&1; then
  echo "  Đang cài rsync..."
  apt-get install -y -qq rsync >/dev/null 2>&1 || die "không cài được rsync. Cài tay: apt install -y rsync"
fi

# age mã hoá bản sao lưu (feature 048). Thiếu age vẫn sao lưu được ở dạng rõ, nên chỉ cảnh báo
# — trừ khi khoá đã được cấu hình: lúc đó thiếu age là mọi lần sao lưu thất bại.
if ! command -v age >/dev/null 2>&1 || ! command -v age-keygen >/dev/null 2>&1; then
  echo "  Đang cài age (mã hoá bản sao lưu)..."
  if ! apt-get install -y -qq age >/dev/null 2>&1; then
    [ -n "$(sed -n 's/^BACKUP_AGE_RECIPIENT=//p' .env 2>/dev/null | tail -n1)" ] \
      && die "không cài được age mà khoá sao lưu đã bật. Cài tay: apt install -y age"
    warn "không cài được age — bản sao lưu sẽ ở DẠNG RÕ. Cài tay: apt install -y age"
  fi
fi
ok "rsync: $(rsync --version | head -1 | awk '{print $3}')"

# check-uptime.sh thử dịch vụ bằng curl, send-alert.sh gửi email và webhook bằng curl;
# thiếu nó thì cron cảnh báo sập chạy mỗi phút chỉ để thoát với lỗi.
if ! command -v curl >/dev/null 2>&1; then
  echo "  Đang cài curl..."
  apt-get install -y -qq curl >/dev/null 2>&1 || die "không cài được curl. Cài tay: apt install -y curl"
fi
ok "curl dùng được"

# Mọi script mà bước đặt lịch bên dưới gọi tới phải có mặt TRƯỚC khi đặt lịch: cron trỏ
# vào file không tồn tại sẽ lỗi trong im lặng, và cảnh báo tưởng đang canh thực ra chưa
# từng chạy.
for script in backup-prod.sh check-disk-space.sh pg-health.sh check-uptime.sh health-summary.sh send-alert.sh restore-prod.sh; do
  [ -f "scripts/$script" ] || die "thiếu scripts/$script"
  chmod +x "scripts/$script"
done
ok "Các script sao lưu và cảnh báo đã sẵn sàng"

# ---------------------------------------------------------------- 2. Dò cấu hình

step "2/7  Dò tên container và mạng Docker"

# Tự dò thay vì hardcode: mỗi bản cài đặt tên project khác nhau, và cron chạy không có
# biến môi trường nào để sửa sai giúp.
detect_container() { docker ps --format '{{.Names}}' | grep -m1 "$1" || true; }

PG_CONTAINER="$(detect_container postgres)"
BACKEND_CONTAINER="$(detect_container backend)"
MINIO_CONTAINER="$(detect_container minio)"

[ -n "$PG_CONTAINER" ] || die "không thấy container Postgres đang chạy. Bật hệ thống lên trước: docker compose up -d"
[ -n "$MINIO_CONTAINER" ] || die "không thấy container MinIO đang chạy."

MINIO_NETWORK="$(docker inspect "$MINIO_CONTAINER" \
  --format '{{range $name, $_ := .NetworkSettings.Networks}}{{$name}}{{break}}{{end}}')"

ok "Postgres : $PG_CONTAINER"
ok "Backend  : ${BACKEND_CONTAINER:-(không thấy)}"
ok "Mạng     : $MINIO_NETWORK"

# ---------------------------------------------------------------- 3. Ghi .env

step "3/7  Cấu hình trong .env"

# Đặt giá trị cho một khoá. Không ghi đè khoá đã có giá trị khác rỗng, trừ khi người
# dùng chỉ định rõ qua cờ dòng lệnh — cài lại lần hai không được xoá thiết lập lần một.
set_env() {
  local key="$1" value="$2" force="${3:-0}"
  local current
  current="$(sed -n "s/^[[:space:]]*${key}=//p" .env | tail -n1)"
  if [ -n "$current" ] && [ "$force" = "0" ]; then
    ok "$key giữ nguyên ($current)"
    return
  fi
  if grep -q "^${key}=" .env; then
    sed -i "s|^${key}=.*|${key}=${value}|" .env
  else
    printf '%s=%s\n' "$key" "$value" >> .env
  fi
  ok "$key = ${value:-(trống)}"
}

grep -q '^# --- Sao lưu' .env || printf '\n# --- Sao lưu (setup-backup.sh) ---\n' >> .env

set_env PG_CONTAINER "$PG_CONTAINER" 1
set_env BACKEND_CONTAINER "$BACKEND_CONTAINER" 1
set_env MINIO_NETWORK "$MINIO_NETWORK" 1
set_env BACKUP_RETENTION_DAYS "${RETENTION:-14}" "$([ -n "$RETENTION" ] && echo 1 || echo 0)"
set_env BACKUP_RSYNC_DEST "$RSYNC_DEST" "$([ -n "$RSYNC_DEST" ] && echo 1 || echo 0)"
set_env BACKUP_RCLONE_DEST "" 0
set_env BACKUP_BUNDLE "${BUNDLE:-0}" "$([ -n "$BUNDLE" ] && echo 1 || echo 0)"
set_env DISK_WARN_PERCENT 70 0
set_env DISK_CRIT_PERCENT 85 0
set_env DISK_ALERT_WEBHOOK "$WEBHOOK" "$([ -n "$WEBHOOK" ] && echo 1 || echo 0)"
set_env BACKUP_SCHEDULE_TZ Asia/Ho_Chi_Minh 0

# ---------------------------------------------------------------- 3b. Khoá sao lưu

step "3b/7 Khoá mã hoá bản sao lưu"

has_existing_backups() {
  compgen -G "backups/pg_*.sql.gz" >/dev/null 2>&1 || compgen -G "backups/manifest_*.txt" >/dev/null 2>&1
}

if [ -n "$(sed -n 's/^BACKUP_AGE_RECIPIENT=//p' .env | tail -n1)" ]; then
  ok "Bản sao lưu được mã hoá (key-id $(sed -n 's/^BACKUP_KEY_ID=//p' .env | tail -n1))"
elif ! has_existing_backups; then
  # Bản cài mới: không có lý do gì để bắt đầu bằng bản sao lưu dạng rõ (spec 048, Clarification).
  [ -t 0 ] || die "bản cài mới phải tạo khoá sao lưu — cần người giữ khoá nhập mật khẩu.
       Chạy trực tiếp trên terminal: sudo ./scripts/backup-key.sh init  rồi chạy lại script này."
  echo "  Bản cài mới — tạo khoá sao lưu. Cần NGƯỜI GIỮ KHOÁ có mặt để đặt mật khẩu."
  ./scripts/backup-key.sh init
else
  warn "Bản sao lưu đang ở DẠNG RÕ: ai lấy được thư mục sao lưu là đọc được mọi tin nhắn và tệp."
  echo "    Bật mã hoá (cần người giữ khoá):  sudo ./scripts/backup-key.sh init"
fi

# ---------------------------------------------------------------- 4. Cron

step "4/7  Vá các lỗi khiến bản sao lưu không khôi phục được"

# Một bản dump chỉ có giá trị nếu nạp lại được TRỌN VẸN. Có những lỗi trong schema không
# gây phiền gì khi hệ thống chạy bình thường, nhưng làm việc khôi phục dừng giữa chừng —
# dữ liệu đã vào nhưng index và ràng buộc tạo sau đó thì không. Nhìn qua tưởng thành
# công. Kiểm và vá ở đây, trước khi tạo bản sao lưu đầu tiên.
POSTGRES_USER="$(sed -n 's/^[[:space:]]*POSTGRES_USER=//p' .env | tail -n1 | tr -d '\042\047')"
POSTGRES_DB="$(sed -n 's/^[[:space:]]*POSTGRES_DB=//p' .env | tail -n1 | tr -d '\042\047')"

pg_query() { docker exec -i "$PG_CONTAINER" psql -tA -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "$1"; }

# search_normalize (tìm kiếm bỏ dấu) gọi `unaccent` không kèm schema. pg_dump đặt
# search_path rỗng trong file dump để chống chiếm quyền qua schema giả, nên cái tên trần
# đó không tra ra được và việc khôi phục dừng ngay tại lệnh CREATE INDEX đầu tiên dùng
# tới nó. Ghi rõ schema là hết; kết quả hàm trả về không đổi nên index cũ vẫn đúng và
# không phải xây lại. Bản vá chính thức là migration V64 — đoạn này để những máy chưa
# kịp cập nhật backend vẫn có bản sao lưu khôi phục được.
if [ -n "$(pg_query "SELECT 1 FROM pg_proc WHERE proname = 'search_normalize'" 2>/dev/null)" ]; then
  # Đọc ra biến rồi mới so khớp, không `psql | grep -q`: grep thoát sớm làm psql đứt ống
  # và dưới `pipefail` cả câu lệnh bị tính là thất bại dù nội dung hoàn toàn đúng.
  SEARCH_NORMALIZE_SRC="$(pg_query "SELECT prosrc FROM pg_proc WHERE proname = 'search_normalize'" 2>/dev/null || true)"
  if [ "${SEARCH_NORMALIZE_SRC#*public.unaccent}" != "$SEARCH_NORMALIZE_SRC" ]; then
    ok "search_normalize đã đúng"
  else
    docker exec -i "$PG_CONTAINER" psql -q -U "$POSTGRES_USER" -d "$POSTGRES_DB" <<'PATCH' >/dev/null
CREATE OR REPLACE FUNCTION search_normalize(text)
    RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT
AS $$ SELECT lower(public.unaccent('public.unaccent'::regdictionary, $1)) $$;
PATCH
    ok "Đã vá search_normalize — bản cũ làm việc khôi phục dừng giữa chừng"
  fi
else
  ok "Không có search_normalize, không cần vá"
fi

step "5/7  Đặt lịch tự động"

# Đánh dấu bằng cặp mốc để lần chạy sau thay đúng khối này, không nhân bản dòng cron.
CRON_BEGIN='# >>> app-chat sao lưu (setup-backup.sh) >>>'
CRON_END='# <<< app-chat sao lưu <<<'

# Giờ trong lịch là giờ của khách (BACKUP_SCHEDULE_TZ), không phải giờ máy chủ: VPS
# thường để UTC, nên viết thẳng "0 2 * * *" là sao lưu lúc 09:00 sáng giờ Việt Nam, giữa
# giờ làm việc. Hợp đồng hứa sao lưu lúc 03:00 theo giờ của khách.
SCHEDULE_TZ="$(sed -n 's/^[[:space:]]*BACKUP_SCHEDULE_TZ=//p' .env | tail -n1 | tr -d '\042\047')"
[ -f "/usr/share/zoneinfo/$SCHEDULE_TZ" ] \
  || die "không có múi giờ '$SCHEDULE_TZ' (BACKUP_SCHEDULE_TZ trong .env). Ví dụ đúng: Asia/Ho_Chi_Minh"

# "HH:MM" theo giờ của khách → "phút giờ" theo giờ máy chủ, đúng thứ tự hai cột đầu của cron.
cron_at() { date -d "TZ=\"$SCHEDULE_TZ\" $1" '+%-M %-H'; }

BACKUP_AT="$(cron_at 03:00)"
DISK_CHECK_AT="$(cron_at 07:00)"
PG_HEALTH_AT="$(cron_at 07:30)"
HEALTH_SUMMARY_AT="$(cron_at 07:45)"
RESTORE_DRILL_AT="$(cron_at 04:00)"

NEW_CRON="$(
  crontab -l 2>/dev/null | sed "/$CRON_BEGIN/,/$CRON_END/d" || true
  cat <<EOF
$CRON_BEGIN
# Giờ ghi trong chú thích là giờ $SCHEDULE_TZ; hai cột đầu đã đổi sang giờ máy chủ.
# Sao lưu hằng ngày 03:00
$BACKUP_AT * * * cd $DEPLOY_DIR && ./scripts/backup-prod.sh >> /var/log/chat-backup.log 2>&1
# Cảnh báo đĩa đầy 07:00 — im lặng khi bình thường. Mọi dòng đều ghi ra file log: máy
# không cài trình gửi thư thì cron vứt output đi, kèm cả lý do gửi cảnh báo thất bại.
$DISK_CHECK_AT * * * cd $DEPLOY_DIR && ./scripts/check-disk-space.sh >> /var/log/chat-disk.log 2>&1
# Sức khoẻ Postgres 07:30
$PG_HEALTH_AT * * * cd $DEPLOY_DIR && ./scripts/pg-health.sh >> /var/log/chat-pg-health.log 2>&1
# Dịch vụ sập — thử mỗi phút, chỉ ghi log và báo khi có báo động
* * * * * cd $DEPLOY_DIR && ./scripts/check-uptime.sh >> /var/log/chat-uptime.log 2>&1
# Bản tóm tắt tình trạng 07:45 — gửi cả khi mọi thứ ổn: sáng nào không thấy tin là máy có chuyện
$HEALTH_SUMMARY_AT * * * cd $DEPLOY_DIR && ./scripts/health-summary.sh --send >> /var/log/chat-health-summary.log 2>&1
# Diễn tập khôi phục 04:00 mùng 1 hằng tháng — backup chưa thử khôi phục là backup chưa
# được chứng minh. Chạy vào database tạm, không chạm dữ liệu thật. Bản mã hoá thì máy chủ
# không có khoá giải mã, nên lịch này chỉ kiểm toàn vẹn; diễn tập đầy đủ do người giữ khoá
# chạy (check-protection.sh nhắc khi quá 90 ngày). Cột ngày của cron tính
# theo giờ máy chủ, mà 04:00 mùng 1 giờ Việt Nam vẫn là ngày cuối tháng trước theo UTC,
# nên lịch chạy mỗi ngày và tự kiểm tra hôm nay có phải mùng 1 theo giờ của khách không.
$RESTORE_DRILL_AT * * * [ "\$(TZ=$SCHEDULE_TZ date +\%d)" = 01 ] && cd $DEPLOY_DIR && ./scripts/restore-prod.sh >> /var/log/chat-restore-drill.log 2>&1
$CRON_END
EOF
)"
printf '%s\n' "$NEW_CRON" | crontab -
ok "Lịch theo giờ $SCHEDULE_TZ (máy chủ đang để giờ $(date +%Z))"
ok "Sao lưu 03:00 hằng ngày → /var/log/chat-backup.log"
ok "Cảnh báo đĩa 07:00 → /var/log/chat-disk.log, sức khoẻ Postgres 07:30 → /var/log/chat-pg-health.log"
ok "Cảnh báo dịch vụ sập mỗi phút → /var/log/chat-uptime.log"
ok "Bản tóm tắt tình trạng 07:45 hằng ngày → webhook + /var/log/chat-health-summary.log"
ok "Diễn tập khôi phục 04:00 mùng 1 → /var/log/chat-restore-drill.log"

# ---------------------------------------------------------------- 5+6. Chạy thử

if [ "$RUN_TEST" -eq 1 ]; then
  step "6/7  Chạy thử một lần sao lưu"
  ./scripts/backup-prod.sh

  step "7/7  Diễn tập khôi phục"
  # Chứng minh ngay tại đây rằng bản vừa tạo dùng được, thay vì tin là nó dùng được. Bản mã
  # hoá: kiểm toàn vẹn ở đây; người giữ khoá diễn tập đầy đủ bằng --key.
  ./scripts/restore-prod.sh
else
  step "6/7  Bỏ qua chạy thử (--no-test)"
fi

step "Kiểm tra bảo vệ dữ liệu"
# Chỉ báo cáo — mục Chưa đạt không làm việc cài sao lưu thất bại.
./scripts/check-protection.sh || true

# ---------------------------------------------------------------- Tổng kết

echo
echo "════════════════════════════════════════════════════════════"
echo " Sao lưu tự động đã cài xong."
echo "════════════════════════════════════════════════════════════"
echo
echo " Từ giờ máy tự sao lưu mỗi đêm. Việc của bạn:"
echo
echo "   Xem có bản nào   :  sudo ./scripts/restore-prod.sh --list"
echo "   Kiểm tra backup  :  sudo ./scripts/restore-prod.sh"
echo "   Khôi phục thật   :  sudo ./scripts/restore-prod.sh <file hoặc thư mục> --apply --key <file khoá>"
echo "   Diễn tập đầy đủ  :  sudo ./scripts/restore-prod.sh --key <file khoá>   (người giữ khoá, ≥ 3 tháng/lần)"
echo "   Kiểm tra bảo vệ  :  sudo ./scripts/check-protection.sh"
echo

CURRENT_RSYNC="$(sed -n 's/^BACKUP_RSYNC_DEST=//p' .env | tail -n1)"
CURRENT_RCLONE="$(sed -n 's/^BACKUP_RCLONE_DEST=//p' .env | tail -n1)"
if [ -z "$CURRENT_RSYNC" ] && [ -z "$CURRENT_RCLONE" ]; then
  warn "Backup đang nằm CÙNG Ổ ĐĨA với dữ liệu gốc."
  echo "    Hỏng ổ, mất máy chủ hay dính mã độc là mất cả hai. Khi có máy/NAS nhận:"
  echo "      sudo ./scripts/setup-backup.sh --rsync-dest user@may-khac:/duong/dan/"
  echo
fi

CURRENT_WEBHOOK="$(sed -n 's/^DISK_ALERT_WEBHOOK=//p' .env | tail -n1)"
CURRENT_EMAIL="$(sed -n 's/^ALERT_EMAIL_TO=//p' .env | tail -n1)"
if [ -z "$CURRENT_WEBHOOK" ] && [ -z "$CURRENT_EMAIL" ]; then
  warn "Chưa có nơi nhận cảnh báo và bản tóm tắt mỗi sáng (đĩa đầy, Postgres xuống sức, dịch vụ sập)."
  echo "    Mọi cảnh báo hiện chỉ nằm trong file log trên máy này — nghĩa là không ai nhận"
  echo "    được. Điền ALERT_EMAIL_TO và ba dòng ALERT_SMTP_* trong .env (hướng dẫn ở đầu"
  echo "    scripts/send-alert.sh), hoặc đặt webhook Slack/Google Chat/Discord:"
  echo "      sudo ./scripts/setup-backup.sh --webhook https://..."
  echo
else
  # Chứng minh ngay tại đây rằng cảnh báo tới được người nhận, thay vì đợi tới lúc có sự
  # cố thật mới biết mật khẩu SMTP sai.
  if ./scripts/send-alert.sh "Thử cảnh báo" "Nhận được tin này nghĩa là cảnh báo và bản tóm tắt mỗi sáng sẽ tới đúng nơi."; then
    ok "Đã gửi một tin thử tới nơi nhận cảnh báo — kiểm tra hộp thư / kênh chat"
  else
    warn "Gửi thử cảnh báo THẤT BẠI (lý do ở ngay trên). Sửa .env rồi thử lại:"
    echo "      ./scripts/send-alert.sh \"Thử cảnh báo\""
  fi
  echo
fi
