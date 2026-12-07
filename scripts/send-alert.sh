#!/usr/bin/env bash
# Gửi một thông báo tới người vận hành, qua MỌI kênh đã cấu hình trong .env.
#
# Các script cảnh báo (check-uptime, check-disk-space, pg-health, health-summary) đều gửi
# qua đây. Thêm hay đổi kênh nhận chỉ phải sửa một chỗ, và không thể xảy ra chuyện cảnh
# báo sập tới được hộp thư còn cảnh báo đĩa đầy thì không.
#
# Dùng:
#   ./scripts/send-alert.sh "<tiêu đề>" ["<nội dung, có thể nhiều dòng>"]
#
# Gửi thử NGAY sau khi điền .env — đừng đợi tới lúc có sự cố mới biết cấu hình sai:
#   ./scripts/send-alert.sh "Thử cảnh báo" "Nhận được tin này là cấu hình đúng."
#
# Kênh — điền kênh nào thì gửi kênh đó, điền cả hai thì gửi cả hai:
#   Email, qua SMTP của bất kỳ nhà cung cấp nào:
#     ALERT_EMAIL_TO=a@congty.vn,b@congty.vn
#     ALERT_SMTP_URL=smtps://smtp.gmail.com:465
#     ALERT_SMTP_USER=canhbao@gmail.com     # cũng là địa chỉ người gửi
#     ALERT_SMTP_PASSWORD=...               # Gmail: "mật khẩu ứng dụng" 16 ký tự viết liền,
#                                           # KHÔNG phải mật khẩu đăng nhập
#   Webhook (Slack / Google Chat / Discord):
#     DISK_ALERT_WEBHOOK=https://...
#
# Gửi được thì không in gì. Mã thoát: 0 = mọi kênh đã cấu hình đều gửi được, 1 = có kênh
# gửi lỗi, 3 = chưa cấu hình kênh nào — hai trường hợp sau đều in lý do ra stderr.

# Cố ý KHÔNG đặt `-e`: kênh này lỗi không được ngăn kênh kia gửi.
set -uo pipefail

EXIT_USAGE=64
EXIT_NO_CHANNEL=3

TITLE="${1:-}"
BODY="${2:-}"
if [ -z "$TITLE" ]; then
    echo "Dùng: $0 \"<tiêu đề>\" [\"<nội dung>\"]" >&2
    exit "$EXIT_USAGE"
fi

# Đọc .env mà KHÔNG `source` nó: các giá trị cron trong đó không đặt trong nháy
# (APP_AVATAR_GC_CRON=0 0 * * * *), shell sẽ hiểu là lệnh `0` và giết cả script.
read_env() {
    local key="$1"
    [ -f .env ] || return 0
    sed -n "s/^[[:space:]]*${key}=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

WEBHOOK_URL="${DISK_ALERT_WEBHOOK:-$(read_env DISK_ALERT_WEBHOOK)}"
EMAIL_TO="${ALERT_EMAIL_TO:-$(read_env ALERT_EMAIL_TO)}"
SMTP_URL="${ALERT_SMTP_URL:-$(read_env ALERT_SMTP_URL)}"
SMTP_USER="${ALERT_SMTP_USER:-$(read_env ALERT_SMTP_USER)}"
SMTP_PASSWORD="${ALERT_SMTP_PASSWORD:-$(read_env ALERT_SMTP_PASSWORD)}"

SEND_TIMEOUT_SECONDS=15

# Tên máy nằm ngay trong tiêu đề: người nhận cảnh báo từ nhiều máy chủ phải biết máy nào
# đang kêu trước khi đọc bất cứ thứ gì khác.
SUBJECT="[app-chat @ $(hostname)] ${TITLE}"

# Biến văn bản nhiều dòng thành nội dung của một chuỗi JSON: thoát \ và ", nối các dòng
# bằng \n.
json_escape() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' | awk 'NR > 1 {printf "\\n"} {printf "%s", $0}'
}

send_webhook() {
    local text="$SUBJECT"
    [ -n "$BODY" ] && text="${text}"$'\n'"${BODY}"
    curl -fsS -m "$SEND_TIMEOUT_SECONDS" -X POST -H 'Content-Type: application/json' \
        -d "{\"text\": \"$(json_escape "$text")\"}" "$WEBHOOK_URL" >/dev/null
}

# Tiêu đề thư chỉ được chứa ASCII. Chữ có dấu phải bọc theo RFC 2047, không thì nhiều
# hộp thư hiện ra ký tự rác.
encoded_subject() {
    printf '=?UTF-8?B?%s?=' "$(printf '%s' "$SUBJECT" | base64 | tr -d '\n')"
}

# Mật khẩu đi qua một file cấu hình ảo của curl chứ không qua tham số dòng lệnh: tham số
# của tiến trình đang chạy thì ai trên máy cũng đọc được bằng `ps`.
smtp_credentials() {
    printf 'user = "%s:%s"\n' \
        "$(printf '%s' "$SMTP_USER" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')" \
        "$(printf '%s' "$SMTP_PASSWORD" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"
}

email_message() {
    printf 'From: %s\n' "$SMTP_USER"
    printf 'To: %s\n' "$EMAIL_TO"
    printf 'Subject: %s\n' "$(encoded_subject)"
    printf 'Date: %s\n' "$(date -R)"
    printf 'MIME-Version: 1.0\n'
    printf 'Content-Type: text/plain; charset=UTF-8\n'
    printf 'Content-Transfer-Encoding: 8bit\n'
    printf '\n%s\n' "${BODY:-$TITLE}"
}

send_email() {
    local recipients recipient recipient_args=()
    IFS=',' read -r -a recipients <<< "$EMAIL_TO"
    for recipient in "${recipients[@]}"; do
        recipient="${recipient// /}"
        [ -n "$recipient" ] && recipient_args+=(--mail-rcpt "$recipient")
    done
    [ "${#recipient_args[@]}" -gt 0 ] || return 1

    # --ssl-reqd: không bao giờ gửi mật khẩu qua kết nối chưa mã hoá, kể cả khi máy chủ
    # thư cho phép. --crlf: SMTP yêu cầu mỗi dòng kết thúc bằng CRLF.
    email_message | curl -sS -m "$SEND_TIMEOUT_SECONDS" --ssl-reqd --crlf \
        --url "$SMTP_URL" -K <(smtp_credentials) \
        --mail-from "$SMTP_USER" "${recipient_args[@]}" -T - >/dev/null
}

configured_channels=0
failed_channels=0

if [ -n "$EMAIL_TO" ]; then
    configured_channels=$((configured_channels + 1))
    if [ -z "$SMTP_URL" ] || [ -z "$SMTP_USER" ] || [ -z "$SMTP_PASSWORD" ]; then
        echo "Không gửi được email: có ALERT_EMAIL_TO nhưng thiếu ALERT_SMTP_URL / ALERT_SMTP_USER / ALERT_SMTP_PASSWORD trong .env." >&2
        failed_channels=$((failed_channels + 1))
    elif ! send_email; then
        echo "Gửi email thất bại — kiểm tra ALERT_SMTP_* trong .env. Gmail: phải là mật khẩu ứng dụng, 16 ký tự viết liền không dấu cách." >&2
        failed_channels=$((failed_channels + 1))
    fi
fi

if [ -n "$WEBHOOK_URL" ]; then
    configured_channels=$((configured_channels + 1))
    if ! send_webhook; then
        echo "Gửi webhook thất bại — kiểm tra DISK_ALERT_WEBHOOK trong .env." >&2
        failed_channels=$((failed_channels + 1))
    fi
fi

# Phải nói ra chứ không lặng lẽ thoát: người gửi thử bằng tay coi "không in gì" là đã gửi.
# In kèm thư mục đang đứng, vì nguyên nhân hay gặp nhất là chạy sai chỗ nên không thấy .env.
if [ "$configured_channels" -eq 0 ]; then
    echo "Không gửi gì: chưa cấu hình nơi nhận (ALERT_EMAIL_TO hoặc DISK_ALERT_WEBHOOK) trong $(pwd)/.env." >&2
    exit "$EXIT_NO_CHANNEL"
fi
[ "$failed_channels" -eq 0 ]
