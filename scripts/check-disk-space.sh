#!/usr/bin/env bash
# Cảnh báo khi đĩa gần đầy — chạy bằng cron, không phải xem bằng mắt hàng tháng.
#
# Đĩa đầy là kiểu hỏng tệ nhất của stack này: Postgres ngừng ghi (và có thể không
# khởi động lại được), MinIO từ chối upload, người dùng chỉ thấy "gửi tin thất bại".
# Kho tệp đính kèm chỉ tăng một chiều, nên "còn nhiều chỗ" hôm nay không nói lên gì
# về ba tháng sau. Phát hiện ở mức 70% còn kịp xử lý; phát hiện ở 100% thì không.
#
# Dùng:
#   ./scripts/check-disk-space.sh [ĐƯỜNG_DẪN]     # mặc định: thư mục hiện tại
#   ./scripts/check-disk-space.sh -v              # in cả khi mọi thứ bình thường
#
# Cron hàng ngày (im lặng khi ổn, chỉ báo khi vượt ngưỡng). Phải ghi ra file log: cron
# không có nơi nào khác để đổ output, và máy chủ không cài trình gửi thư thì nó vứt đi.
#   0 7 * * *  cd /opt/app-chat && ./scripts/check-disk-space.sh >> /var/log/chat-disk.log 2>&1
#
# Ngưỡng đặt qua .env:
#   DISK_WARN_PERCENT=70      # cảnh báo, còn kịp dọn
#   DISK_CRIT_PERCENT=85      # nguy cấp, phải xử lý trong ngày
# Nơi nhận cảnh báo (email, webhook) cấu hình chung cho mọi script — xem send-alert.sh.
#
# Mã thoát: 0 = bình thường, 1 = vượt ngưỡng cảnh báo, 2 = vượt ngưỡng nguy cấp.
set -euo pipefail

VERBOSE=0
TARGET="."
for arg in "$@"; do
    case "$arg" in
        -v|--verbose) VERBOSE=1 ;;
        *) TARGET="$arg" ;;
    esac
done

# Đọc .env mà KHÔNG `source` nó: các giá trị cron trong đó không đặt trong nháy
# (APP_AVATAR_GC_CRON=0 0 * * * *), shell sẽ hiểu là lệnh `0` và giết cả script.
read_env() {
    local key="$1"
    [ -f .env ] || return 0
    sed -n "s/^[[:space:]]*${key}=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

WARN_PERCENT="${DISK_WARN_PERCENT:-$(read_env DISK_WARN_PERCENT)}"; : "${WARN_PERCENT:=70}"
CRIT_PERCENT="${DISK_CRIT_PERCENT:-$(read_env DISK_CRIT_PERCENT)}"; : "${CRIT_PERCENT:=85}"

# -P giữ mỗi phân vùng trên đúng một dòng; thiếu nó là tên thiết bị dài sẽ xuống
# dòng và awk đọc nhầm cột.
read -r used_percent avail_gb mount_point <<< "$(
    df -P "$TARGET" | awk 'NR==2 {print int($5), int($4/1024/1024), $6}'
)"

status_line="Đĩa ${mount_point}: đã dùng ${used_percent}%, còn trống ${avail_gb} GB"

# Hướng xử lý in kèm cảnh báo: người trực lúc 2h sáng không nên phải đi tìm tài liệu.
remedies() {
    echo "Cách giảm tải, theo thứ tự hiệu quả:"
    echo "  1. Backup: kiểm tra ./backups — đẩy sang máy khác (BACKUP_RSYNC_DEST)"
    echo "     hoặc hạ BACKUP_RETENTION_DAYS trong .env."
    echo "  2. Hạ APP_MY_DOCUMENTS_QUOTA_MB (trần MỖI người dùng — van mạnh nhất)."
    echo "  3. Hạ APP_STORAGE_MAX_VIDEO_MB / APP_STORAGE_MAX_FILE_MB."
    echo "Sửa .env xong chạy: docker compose up -d"
}

# Ghi vào log và gửi đi CÙNG một nội dung, hướng xử lý nằm ngay trong thư: người nhận
# thư thường không phải người vào được máy để đọc log. Gửi qua send-alert.sh để mọi cảnh
# báo đi chung một bộ kênh (email, webhook). Gửi lỗi hay chưa cấu hình kênh nào không
# được đổi mã thoát của script này — cron và các script gọi nó dựa vào mã đó.
alert() {
    local title="$1" body="$2"
    echo "$(date '+%Y-%m-%d %H:%M:%S') ${title}" >&2
    printf '%s\n' "$body" >&2
    "$(dirname "$0")/send-alert.sh" "$title" "$body" || true
}

if [ "$used_percent" -ge "$CRIT_PERCENT" ]; then
    alert "NGUY CẤP — $status_line" \
        "Vượt ngưỡng nguy cấp ${CRIT_PERCENT}%. Postgres sẽ ngừng ghi khi đĩa đầy — xử lý trong hôm nay.
$(remedies)"
    exit 2
fi

if [ "$used_percent" -ge "$WARN_PERCENT" ]; then
    alert "Cảnh báo — $status_line" \
        "Vượt ngưỡng cảnh báo ${WARN_PERCENT}%, còn kịp dọn.
$(remedies)"
    exit 1
fi

[ "$VERBOSE" -eq 1 ] && echo "$status_line — bình thường (ngưỡng ${WARN_PERCENT}%)."
exit 0
