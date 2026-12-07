#!/usr/bin/env bash
# Tình trạng hệ thống trên MỘT màn hình — cho người cần biết "có ổn không" trong mười
# giây, không phải đọc log hay biểu đồ.
#
# Mỗi dòng trả lời một câu hỏi, bằng một trong ba ký hiệu:
#   ✓  ổn, không cần làm gì
#   !  nên để ý, chưa hỏng
#   ✗  đang hỏng hoặc sắp hỏng — xử lý ngay
# Dòng cuối là kết luận. Thấy "Hệ thống ổn" thì không cần đọc gì thêm.
#
# Script này CHỈ ĐỌC: không sửa gì, chạy bao nhiêu lần cũng được. Việc canh và báo động
# từng phút là của check-uptime.sh / check-disk-space.sh / pg-health.sh; đây là bức tranh
# tổng thể để người xem — mở ra khi muốn, hoặc nhận mỗi sáng qua email / webhook.
#
# Dùng (từ thư mục cài đặt, cần quyền chạy docker):
#   sudo ./scripts/health-summary.sh          # in ra màn hình
#   sudo ./scripts/health-summary.sh --send   # in ra, đồng thời gửi qua email / webhook
#                                             # (cấu hình nơi nhận: xem send-alert.sh)
#
# Cron mỗi sáng. Gửi cả khi mọi thứ ổn: tin "Hệ thống ổn" đều đặn chính là bằng chứng máy
# còn sống — sáng nào KHÔNG thấy tin thì máy hoặc mạng của nó đã có chuyện, đúng trường
# hợp mà các script cảnh báo chạy trên chính máy đó không tự báo được.
#   45 7 * * *  cd /opt/app-chat && ./scripts/health-summary.sh --send >> /var/log/chat-health-summary.log 2>&1
#
# Mã thoát: 0 = ổn, 1 = có mục nên để ý, 2 = có mục phải xử lý.

# Cố ý KHÔNG đặt `-e`: mỗi dòng là một phép đo độc lập. Một phép đo trục trặc (thiếu
# công cụ, không đủ quyền) phải hiện thành dòng "không kiểm tra được", chứ không được
# giết cả bản tóm tắt đúng lúc người ta cần nhìn nó nhất.
set -uo pipefail

SEND=0
for arg in "$@"; do
    case "$arg" in
        --send) SEND=1 ;;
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

# Cùng địa chỉ và cùng ngưỡng với các script cảnh báo: bản tóm tắt nói "ổn" trong khi
# cron đang réo vì một ngưỡng khác thì còn tệ hơn không có bản tóm tắt.
BACKEND_URL="${UPTIME_BACKEND_URL:-$(read_env UPTIME_BACKEND_URL)}"; : "${BACKEND_URL:=http://127.0.0.1:8081/actuator/health}"
FRONT_URL="${UPTIME_FRONT_URL:-$(read_env UPTIME_FRONT_URL)}"; : "${FRONT_URL:=http://127.0.0.1/api/health}"
DISK_WARN="${DISK_WARN_PERCENT:-$(read_env DISK_WARN_PERCENT)}"; : "${DISK_WARN:=70}"
DISK_CRIT="${DISK_CRIT_PERCENT:-$(read_env DISK_CRIT_PERCENT)}"; : "${DISK_CRIT:=85}"
ALERT_WEBHOOK="${DISK_ALERT_WEBHOOK:-$(read_env DISK_ALERT_WEBHOOK)}"
ALERT_EMAIL="${ALERT_EMAIL_TO:-$(read_env ALERT_EMAIL_TO)}"
HEARTBEAT_URL="${UPTIME_HEARTBEAT_URL:-$(read_env UPTIME_HEARTBEAT_URL)}"

PROBE_TIMEOUT_SECONDS=5
HTTP_OK="200"

# Bộ nhớ còn dùng được (đã tính cả phần cache trả lại được). Dưới 5% là hệ điều hành sắp
# phải giết tiến trình để lấy chỗ.
MEMORY_WARN_AVAILABLE_PERCENT=10
MEMORY_CRIT_AVAILABLE_PERCENT=5

# Tải trung bình 5 phút so với số nhân: 100% là mọi nhân đều bận, trên đó là việc phải
# xếp hàng chờ.
LOAD_WARN_PERCENT=100
LOAD_CRIT_PERCENT=200

# Sao lưu chạy mỗi đêm; quá 36 giờ không có bản mới nghĩa là ít nhất một đêm đã lỡ.
BACKUP_MAX_AGE_HOURS=36
BACKUP_DIR="backups"

# Let's Encrypt tự gia hạn khi còn 30 ngày, nên xuống dưới 21 ngày nghĩa là việc tự gia
# hạn đã hỏng chứ không phải "sắp tới lượt".
SSL_ENDPOINT="127.0.0.1:443"
SSL_WARN_DAYS=21
SSL_CRIT_DAYS=7

LICENSE_FILE="license.key"
LICENSE_WARN_DAYS=30
LICENSE_CRIT_DAYS=7

UPTIME_LOG="/var/log/chat-uptime.log"
# check-uptime.sh ghi mốc lần chạy gần nhất vào đây (cùng biến, cùng mặc định với nó).
UPTIME_STATE_FILE="${UPTIME_STATE_FILE:-.uptime-state}"
# Cron chạy check-uptime.sh mỗi phút; im quá chừng này là cron hoặc chính script đã hỏng.
UPTIME_MAX_SILENCE_MINUTES=5

# Chỉ kể container tự khởi động lại trong khoảng này: Docker đếm dồn từ lần triển khai,
# và một lần dựng lại từ ba tuần trước mà sáng nào cũng hiện "!" thì người đọc sẽ học
# cách bỏ qua dấu đó.
RESTART_LOOKBACK_HOURS=24

SECONDS_PER_HOUR=3600
SECONDS_PER_DAY=86400

LEVEL_OK=0
LEVEL_WARN=1
LEVEL_CRIT=2
LEVEL_UNKNOWN=3   # không đo được — không phải lỗi, nhưng kết luận phải nói rõ là còn chỗ chưa nhìn thấy

warn_count=0
crit_count=0
unknown_count=0

# Chỉ tô màu khi in ra màn hình; chuyển hướng vào file hay gửi đi thì giữ chữ trơn.
if [ -t 1 ]; then
    GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
else
    GREEN=''; YELLOW=''; RED=''; NC=''
fi

# Bản chữ trơn của mọi thứ đã in, để gửi đi. Khác bản trên màn hình ở một chỗ: nhãn
# không căn cột mà nối bằng dấu hai chấm — hộp thư và ứng dụng chat dùng phông chữ rộng
# hẹp không đều, căn bằng dấu cách ở đó chỉ ra một hàng lởm chởm.
report_text=""

# In một dòng kết quả. Nhãn được căn sẵn bằng dấu cách ngay tại chỗ gọi: printf đếm
# byte chứ không đếm ký tự khi máy chủ chạy locale C, nên %-15s sẽ làm lệch cột với
# mọi nhãn có dấu tiếng Việt.
show() {
    local level="$1" label="$2" message="$3" mark color
    case "$level" in
        "$LEVEL_OK")   mark="✓"; color="$GREEN" ;;
        "$LEVEL_WARN") mark="!"; color="$YELLOW"; warn_count=$((warn_count + 1)) ;;
        "$LEVEL_CRIT") mark="✗"; color="$RED"; crit_count=$((crit_count + 1)) ;;
        *)             mark="–"; color=""; unknown_count=$((unknown_count + 1)) ;;
    esac
    printf '  %b%s%b %s  %s\n' "$color" "$mark" "$NC" "$label" "$message"
    # ${label%"${label##*[! ]}"} cắt các dấu cách căn cột ở cuối nhãn.
    report_text="${report_text}${mark} ${label%"${label##*[! ]}"}: ${message}"$'\n'
}

# In một dòng không thuộc phép đo nào (tiêu đề, dòng trống ngăn nhóm).
say() {
    echo "$1"
    report_text="${report_text}$1"$'\n'
}

# Kết luận làm tiêu đề: tiêu đề thư và dòng thông báo trên điện thoại là thứ duy nhất
# người nhận chắc chắn nhìn thấy, nên nó phải là câu trả lời cho "có ổn không".
send_report() {
    "$(dirname "$0")/send-alert.sh" "$conclusion" "$report_text"
}

# In ra thân phản hồi, rồi mã HTTP trên dòng cuối. Không kết nối được thì mã là 000.
# -k: gọi qua 127.0.0.1 nên tên trong chứng chỉ không khớp; -L: cổng 80 chuyển sang 443.
http_get() {
    curl -ksSL -m "$PROBE_TIMEOUT_SECONDS" -w '\n%{http_code}' "$1" 2>/dev/null
}

# Số ngày từ bây giờ tới một mốc thời gian (âm nếu đã qua). Không in gì khi không đọc
# được mốc đó. Dùng `date -d` của GNU — có trên mọi máy chủ Linux.
days_until() {
    local target_epoch
    # `date -d ""` không báo lỗi mà trả về 0 giờ hôm nay — phải chặn chuỗi rỗng trước.
    [ -n "$1" ] || return 0
    target_epoch="$(date -d "$1" +%s 2>/dev/null)" || return 0
    echo $(( (target_epoch - $(date +%s)) / SECONDS_PER_DAY ))
}

check_backend() {
    local response http_code
    response="$(http_get "$BACKEND_URL")"
    http_code="${response##*$'\n'}"

    if [ "$http_code" = "$HTTP_OK" ]; then
        show "$LEVEL_OK" "Backend + CSDL " "đang chạy, nối được cơ sở dữ liệu"
    elif [ -z "$http_code" ] || [ "$http_code" = "000" ]; then
        show "$LEVEL_CRIT" "Backend + CSDL " "backend KHÔNG phản hồi — xem: docker compose logs --tail 100 backend"
    else
        show "$LEVEL_CRIT" "Backend + CSDL " "backend báo hỏng (HTTP $http_code) — xem: curl -s $BACKEND_URL"
    fi
}

# Một request, hai dòng kết quả: /api/health đi qua nginx vừa chứng minh cửa vào thông,
# vừa mang trạng thái máy chủ realtime trong thân phản hồi.
check_front_door() {
    local response http_code body
    response="$(http_get "$FRONT_URL")"
    http_code="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$http_code" != "$HTTP_OK" ]; then
        show "$LEVEL_CRIT" "Cửa vào (nginx)" "người dùng KHÔNG vào được app — xem: docker compose ps nginx"
        show "$LEVEL_UNKNOWN" "Realtime       " "không kiểm tra được vì cửa vào đang hỏng"
        return
    fi

    case "$body" in
        *'"realtime":"UP"'*)
            show "$LEVEL_OK" "Cửa vào (nginx)" "người dùng vào được app"
            show "$LEVEL_OK" "Realtime       " "tin nhắn tới tức thời" ;;
        *'"realtime":"DOWN"'*)
            show "$LEVEL_OK" "Cửa vào (nginx)" "người dùng vào được app"
            show "$LEVEL_CRIT" "Realtime       " "Centrifugo KHÔNG phản hồi — xem: docker compose logs --tail 50 centrifugo" ;;
        *)
            show "$LEVEL_WARN" "Cửa vào (nginx)" "có trả lời nhưng không phải từ backend — kiểm tra UPTIME_FRONT_URL trong .env"
            show "$LEVEL_UNKNOWN" "Realtime       " "không kiểm tra được" ;;
    esac
}

check_containers() {
    local container_ids rows running=0 finished_jobs=0 broken="" restarted="" summary
    local service state exit_code health restart_policy restart_count started_at started_epoch
    local restart_cutoff=$(( $(date +%s) - RESTART_LOOKBACK_HOURS * SECONDS_PER_HOUR ))

    # Lọc theo thư mục cài đặt chứ không theo tên: hai bản cài trên cùng một máy không
    # lẫn vào nhau, và không phụ thuộc cách đặt tên container.
    container_ids="$(docker ps -aq --filter "label=com.docker.compose.project.working_dir=$(pwd)" 2>/dev/null)"
    if [ -z "$container_ids" ]; then
        show "$LEVEL_UNKNOWN" "Container      " "không thấy container nào — chạy từ thư mục cài đặt, bằng sudo"
        return
    fi

    # shellcheck disable=SC2086  # cố ý tách từ: mỗi id là một tham số
    rows="$(docker inspect $container_ids --format \
        '{{index .Config.Labels "com.docker.compose.service"}}|{{.State.Status}}|{{.State.ExitCode}}|{{if .State.Health}}{{.State.Health.Status}}{{end}}|{{.HostConfig.RestartPolicy.Name}}|{{.RestartCount}}|{{.State.StartedAt}}' 2>/dev/null)"

    while IFS='|' read -r service state exit_code health restart_policy restart_count started_at; do
        [ -n "$service" ] || continue
        if [ "$state" = "running" ] && [ "$health" != "unhealthy" ]; then
            running=$((running + 1))
            # Đang chạy chưa chắc là khoẻ: `restart: always` dựng lại container chết trong vài
            # giây. StartedAt là lần dựng lại gần nhất.
            if [ "${restart_count:-0}" -gt 0 ]; then
                started_epoch="$(date -d "$started_at" +%s 2>/dev/null)"
                if [ -n "$started_epoch" ] && [ "$started_epoch" -ge "$restart_cutoff" ]; then
                    restarted="${restarted}${restarted:+, }${service} lúc $(date -d "@$started_epoch" '+%H:%M %d/%m') (lần thứ ${restart_count} kể từ lần triển khai)"
                fi
            fi
        elif [ "$state" = "exited" ] && [ "$exit_code" = "0" ] && [ "$restart_policy" = "no" ]; then
            # Job chạy một lần (minio-init, sticker-seed): thoát mã 0 là đã xong việc.
            # Phân biệt bằng chính sách restart, vì một service bị dừng tay cũng thoát mã 0.
            finished_jobs=$((finished_jobs + 1))
        else
            broken="${broken}${broken:+, }${service} (${health:-$state})"
        fi
    done <<< "$rows"

    if [ -n "$broken" ]; then
        show "$LEVEL_CRIT" "Container      " "KHÔNG chạy bình thường: ${broken}"
    elif [ -n "$restarted" ]; then
        # Bị giết vì hết bộ nhớ thì tiến trình không kịp ghi gì vào log của nó — dấu vết
        # chỉ còn trong log của kernel.
        show "$LEVEL_WARN" "Container      " "${running} đang chạy, nhưng tự khởi động lại trong ${RESTART_LOOKBACK_HOURS} giờ qua: ${restarted} — xem: docker compose logs --tail 100 <tên>; log trống là hết bộ nhớ: sudo dmesg | grep -i oom"
    else
        summary="${running} đang chạy"
        [ "$finished_jobs" -gt 0 ] && summary="${summary}, ${finished_jobs} job một lần đã xong"
        show "$LEVEL_OK" "Container      " "$summary"
    fi
}

check_disk() {
    local used_percent avail_gb level="$LEVEL_OK"
    # -P giữ mỗi phân vùng trên đúng một dòng, không thì tên thiết bị dài làm lệch cột.
    read -r used_percent avail_gb <<< "$(df -P . | awk 'NR==2 {print int($5), int($4/1024/1024)}')"

    if [ "$used_percent" -ge "$DISK_CRIT" ]; then level="$LEVEL_CRIT"
    elif [ "$used_percent" -ge "$DISK_WARN" ]; then level="$LEVEL_WARN"
    fi
    show "$level" "Đĩa            " "đã dùng ${used_percent}%, còn trống ${avail_gb} GB"
}

check_memory() {
    local total_kb available_kb available_percent level="$LEVEL_OK"
    [ -r /proc/meminfo ] || return 0   # không phải Linux — bỏ dòng này
    total_kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
    available_kb="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
    available_percent=$((available_kb * 100 / total_kb))

    if [ "$available_percent" -lt "$MEMORY_CRIT_AVAILABLE_PERCENT" ]; then level="$LEVEL_CRIT"
    elif [ "$available_percent" -lt "$MEMORY_WARN_AVAILABLE_PERCENT" ]; then level="$LEVEL_WARN"
    fi
    show "$level" "Bộ nhớ         " "$(awk -v a="$available_kb" -v t="$total_kb" \
        'BEGIN {printf "còn dùng được %.1f GB trên %.1f GB", a/1048576, t/1048576}') (${available_percent}%)"
}

check_cpu_load() {
    local load_5min cores load_percent level="$LEVEL_OK"
    [ -r /proc/loadavg ] || return 0   # không phải Linux — bỏ dòng này
    load_5min="$(awk '{print $2}' /proc/loadavg)"
    cores="$(nproc)"
    load_percent="$(awk -v l="$load_5min" -v c="$cores" 'BEGIN {printf "%d", l * 100 / c}')"

    if [ "$load_percent" -ge "$LOAD_CRIT_PERCENT" ]; then level="$LEVEL_CRIT"
    elif [ "$load_percent" -ge "$LOAD_WARN_PERCENT" ]; then level="$LEVEL_WARN"
    fi
    show "$level" "Tải CPU        " "${load_percent}% sức máy trong 5 phút qua (${cores} nhân)"
}

check_backup() {
    local newest fresh stamp
    newest="$(ls -t "$BACKUP_DIR"/pg_*.sql.gz 2>/dev/null | head -n1)"
    if [ -z "$newest" ]; then
        show "$LEVEL_CRIT" "Sao lưu        " "CHƯA có bản sao lưu nào — chạy: sudo ./scripts/setup-backup.sh"
        return
    fi

    # Tên file là pg_YYYYMMDD-HHMMSS.sql.gz — đổi ra ngày/tháng giờ:phút cho dễ đọc.
    stamp="${newest##*/pg_}"
    stamp="${stamp:6:2}/${stamp:4:2} ${stamp:9:2}:${stamp:11:2}"

    fresh="$(find "$BACKUP_DIR" -maxdepth 1 -name 'pg_*.sql.gz' -mmin "-$((BACKUP_MAX_AGE_HOURS * 60))" | head -n1)"
    if [ -n "$fresh" ]; then
        show "$LEVEL_OK" "Sao lưu        " "bản mới nhất lúc ${stamp}"
    else
        show "$LEVEL_CRIT" "Sao lưu        " "bản mới nhất lúc ${stamp} — ĐÃ QUÁ ${BACKUP_MAX_AGE_HOURS} GIỜ, xem: tail /var/log/chat-backup.log"
    fi
}

# Đọc chứng chỉ mà nginx đang THẬT SỰ phát ra, không đọc file trên đĩa: chứng chỉ đã gia
# hạn nhưng nginx chưa nạp lại thì file mới mà người dùng vẫn nhận bản cũ.
check_ssl_certificate() {
    local not_after days_left
    not_after="$(timeout "$PROBE_TIMEOUT_SECONDS" openssl s_client -connect "$SSL_ENDPOINT" </dev/null 2>/dev/null \
        | openssl x509 -noout -enddate 2>/dev/null | cut -d= -f2)"
    days_left="$(days_until "$not_after")"

    if [ -z "$not_after" ] || [ -z "$days_left" ]; then
        show "$LEVEL_UNKNOWN" "Chứng chỉ SSL  " "không đọc được (cổng 443 không trả lời)"
    elif [ "$days_left" -lt 0 ]; then
        show "$LEVEL_CRIT" "Chứng chỉ SSL  " "ĐÃ HẾT HẠN — app báo lỗi bảo mật với mọi người dùng"
    elif [ "$days_left" -lt "$SSL_CRIT_DAYS" ]; then
        show "$LEVEL_CRIT" "Chứng chỉ SSL  " "còn ${days_left} ngày — việc tự gia hạn đang hỏng"
    elif [ "$days_left" -lt "$SSL_WARN_DAYS" ]; then
        show "$LEVEL_WARN" "Chứng chỉ SSL  " "còn ${days_left} ngày — lẽ ra đã phải tự gia hạn"
    else
        show "$LEVEL_OK" "Chứng chỉ SSL  " "còn ${days_left} ngày"
    fi
}

# File license là "<base64 của JSON>.<chữ ký>". Chỉ đọc ngày hết hạn trong phần JSON —
# việc kiểm chữ ký là của backend.
check_license() {
    local expires_at days_left
    [ -f "$LICENSE_FILE" ] || return 0   # chạy từ mã nguồn, không dùng license — bỏ dòng này
    expires_at="$(cut -d. -f1 "$LICENSE_FILE" | base64 -d 2>/dev/null \
        | grep -oE '"expiresAt":"[^"]+"' | cut -d'"' -f4)"
    days_left="$(days_until "$expires_at")"

    if [ -z "$expires_at" ] || [ -z "$days_left" ]; then
        show "$LEVEL_UNKNOWN" "Bản quyền      " "không đọc được ngày hết hạn trong $LICENSE_FILE"
    elif [ "$days_left" -lt 0 ]; then
        show "$LEVEL_CRIT" "Bản quyền      " "ĐÃ HẾT HẠN — hệ thống tự dừng khi hết thời gian ân hạn"
    elif [ "$days_left" -lt "$LICENSE_CRIT_DAYS" ]; then
        show "$LEVEL_CRIT" "Bản quyền      " "còn ${days_left} ngày — gia hạn ngay"
    elif [ "$days_left" -lt "$LICENSE_WARN_DAYS" ]; then
        show "$LEVEL_WARN" "Bản quyền      " "còn ${days_left} ngày — nên gia hạn"
    else
        show "$LEVEL_OK" "Bản quyền      " "còn ${days_left} ngày"
    fi
}

# Cron cảnh báo sập có THẬT SỰ đang canh không, và lần gần nhất nó phải lên tiếng là khi
# nào. check-uptime.sh ghi mốc last_run_at ở mọi lần chạy; chỉ xem file log có tồn tại là
# không đủ — log có từ lần chạy đầu tiên, nên cron bị xoá hay script dừng vì cấu hình sai
# thì dòng này vẫn nói "đang canh" mãi.
check_alerting() {
    local last_run_at last_incident outside=""
    last_run_at="$(sed -n 's/^last_run_at=\([0-9][0-9]*\)$/\1/p' "$UPTIME_STATE_FILE" 2>/dev/null | tail -n1)"
    if [ -z "$last_run_at" ]; then
        show "$LEVEL_WARN" "Cảnh báo sập   " "CHƯA chạy lần nào — chạy: sudo ./scripts/setup-backup.sh --no-test"
        return
    fi
    if [ $(( $(date +%s) - last_run_at )) -gt $(( UPTIME_MAX_SILENCE_MINUTES * 60 )) ]; then
        show "$LEVEL_CRIT" "Cảnh báo sập   " "NGỪNG CHẠY từ $(date -d "@$last_run_at" '+%H:%M %d/%m') — dịch vụ sập sẽ không ai được báo; xem: sudo crontab -l, tail $UPTIME_LOG"
        return
    fi
    if [ -z "$ALERT_WEBHOOK" ] && [ -z "$ALERT_EMAIL" ]; then
        show "$LEVEL_WARN" "Cảnh báo sập   " "đang canh nhưng CHƯA có nơi nhận — điền ALERT_EMAIL_TO trong .env (xem send-alert.sh)"
        return
    fi

    [ -n "$HEARTBEAT_URL" ] && outside=", có heartbeat ra ngoài máy"
    last_incident="$(grep 'SỰ CỐ' "$UPTIME_LOG" 2>/dev/null | tail -n1 | cut -c1-16)"
    if [ -z "$last_incident" ]; then
        show "$LEVEL_OK" "Cảnh báo sập   " "đang canh${outside}, chưa ghi nhận sự cố nào"
    else
        show "$LEVEL_OK" "Cảnh báo sập   " "đang canh${outside}; sự cố gần nhất lúc ${last_incident} (xem: tail $UPTIME_LOG)"
    fi
}

echo
say "Tình trạng hệ thống — $(hostname) — $(date '+%d/%m/%Y %H:%M')"
say ""

check_backend
check_front_door
check_containers
say ""
check_disk
check_memory
check_cpu_load
say ""
check_backup
check_ssl_certificate
check_license
check_alerting

if [ "$crit_count" -gt 0 ]; then
    conclusion="Có ${crit_count} mục PHẢI XỬ LÝ (✗)"
    [ "$warn_count" -gt 0 ] && conclusion="${conclusion}, ${warn_count} mục nên để ý (!)"
    conclusion="${conclusion}."
    conclusion_color="$RED"
    exit_code=2
elif [ "$warn_count" -gt 0 ]; then
    conclusion="Đang chạy được, có ${warn_count} mục nên để ý (!)."
    conclusion_color="$YELLOW"
    exit_code=1
else
    conclusion="Hệ thống ổn."
    conclusion_color="$GREEN"
    exit_code=0
fi
# "Ổn" mà còn mục không đo được là ổn trong phạm vi nhìn thấy — nói thẳng ra, đừng để
# người đọc tưởng mọi thứ đã được kiểm.
if [ "$unknown_count" -gt 0 ]; then
    conclusion="${conclusion} Còn ${unknown_count} mục không kiểm tra được (–)."
fi
printf '\n%bKẾT LUẬN: %s%b\n\n' "$conclusion_color" "$conclusion" "$NC"

[ "$SEND" -eq 1 ] && send_report
exit "$exit_code"
