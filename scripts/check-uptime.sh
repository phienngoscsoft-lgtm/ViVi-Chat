#!/usr/bin/env bash
# Báo động khi dịch vụ sập — chạy bằng cron MỖI PHÚT, không phải đợi người dùng gọi điện.
#
# Hai script cảnh báo kia (check-disk-space.sh, pg-health.sh) săn thứ hỏng CHẬM, mỗi ngày
# nhìn một lần là đủ. Script này săn thứ hỏng NGAY: backend chết vì hết bộ nhớ, license
# hết hạn làm backend không khởi động được, Postgres ngừng nhận kết nối, nginx không lên
# sau khi máy khởi động lại. `restart: always` tự dựng lại container, nhưng không cứu
# được thứ chết vì nguyên nhân vẫn còn nguyên đó — và không báo cho ai biết.
#
# Ba phép thử, đi từ trong ra ngoài:
#   1. Backend tự khai — /actuator/health trên cổng quản trị: tiến trình còn sống và nối
#      được cơ sở dữ liệu.
#   2. Cửa vào — /api/health đi QUA nginx: đúng con đường người dùng đi, kèm trạng thái
#      máy chủ realtime. Backend khoẻ mà nginx chết thì với người dùng app vẫn là sập;
#      chỉ thử cổng nội bộ sẽ không bao giờ thấy điều đó.
#   3. Container tự khởi động lại — `restart: always` dựng lại container chết trong vài
#      giây, nhanh tới mức hai phép thử trên có thể không lần nào kịp thấy. Docker đếm số
#      lần đó; số tăng giữa hai lần chạy là có container vừa chết. Cần quyền chạy docker
#      (cron của root có sẵn); không có quyền thì phép thử này tự bỏ qua.
#
# Chạy mỗi phút nhưng KHÔNG báo mỗi phút. Một ĐỢT HỎNG mở ra ở lần hỏng đầu tiên và chỉ
# khép lại khi đã ổn UPTIME_STABLE_MINUTES phút liền — một lần thử lọt qua giữa chừng
# không xoá được nó. Nhờ vậy dịch vụ chập chờn (chết, tự dựng lại, chết tiếp) vẫn bị báo,
# thay vì được "tha" mỗi lần kịp sống lại một phút. Chỉ lên tiếng ở ba thời điểm:
#   - SỰ CỐ               khi đợt hỏng đã tích đủ UPTIME_FAIL_THRESHOLD lần hỏng.
#   - VẪN CHƯA KHÔI PHỤC  nhắc lại mỗi UPTIME_REMIND_MINUTES phút chừng nào đợt còn mở.
#   - ĐÃ KHÔI PHỤC        khi một đợt đã báo khép lại.
# Đợt khép lại trước khi tới ngưỡng (một lần triển khai lại backend) thì không ai bị làm
# phiền.
#
# Dùng:
#   ./scripts/check-uptime.sh        # im lặng khi không có gì đổi — dạng dùng cho cron
#   ./scripts/check-uptime.sh -v     # in kết quả từng phép thử
#
# Cron mỗi phút. File log chỉ thêm dòng khi có báo động, nên nó chính là nhật ký sự cố:
#   * * * * *  cd /opt/app-chat && ./scripts/check-uptime.sh >> /var/log/chat-uptime.log 2>&1
#
# Cấu hình qua .env:
#   UPTIME_FAIL_THRESHOLD=3          # số lần hỏng trong một đợt trước khi báo
#   UPTIME_STABLE_MINUTES=5          # ổn chừng này phút liền mới coi là đã khôi phục
#   UPTIME_REMIND_MINUTES=30         # nhắc lại sau mỗi chừng này phút
#   UPTIME_HEARTBEAT_URL=            # canh từ bên ngoài — xem GIỚI HẠN bên dưới
#   UPTIME_BACKEND_URL=http://127.0.0.1:8081/actuator/health
#   UPTIME_FRONT_URL=http://127.0.0.1/api/health
# Nơi nhận cảnh báo (email, webhook) cấu hình chung cho mọi script — xem send-alert.sh.
#
# GIỚI HẠN: script chạy trên chính cái máy nó canh. Máy mất nguồn, mất mạng hay treo cứng
# thì không còn ai gửi cảnh báo. Hai thứ đặt NGOÀI máy này phủ chỗ đó (hướng dẫn: mục
# "Canh từ bên ngoài" trong deploy-runbook-onprem.md):
#   - Một dịch vụ gọi vào https://<domain>/api/health (UptimeRobot): người dùng có vào
#     được app không.
#   - Heartbeat (healthchecks.io): lần chạy nào script cũng gọi UPTIME_HEARTBEAT_URL; quá
#     vài phút không thấy gọi thì dịch vụ đó báo. Máy chết, cron ngừng hay chính script
#     này hỏng đều ra cùng một dấu hiệu — im lặng.
#
# Mã thoát: 0 = mọi phép thử đều qua, 2 = có phép thử hỏng.
set -euo pipefail

VERBOSE=0
for arg in "$@"; do
    case "$arg" in
        -v|--verbose) VERBOSE=1 ;;
        *) echo "Tham số không hiểu: $arg" >&2; exit 64 ;;
    esac
done

command -v curl >/dev/null 2>&1 || { echo "Thiếu curl. Cài bằng: apt install -y curl" >&2; exit 64; }

# Đọc .env mà KHÔNG `source` nó: các giá trị cron trong đó không đặt trong nháy
# (APP_AVATAR_GC_CRON=0 0 * * * *), shell sẽ hiểu là lệnh `0` và giết cả script.
read_env() {
    local key="$1"
    [ -f .env ] || return 0
    sed -n "s/^[[:space:]]*${key}=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//"
}

# Mặc định 3 lần: một lần cập nhật hay khởi động lại backend làm hỏng 1–2 lần thử, báo
# sớm hơn thế là mỗi lần triển khai lại réo một lần và người nhận sẽ học cách bỏ qua.
FAIL_THRESHOLD="${UPTIME_FAIL_THRESHOLD:-$(read_env UPTIME_FAIL_THRESHOLD)}"; : "${FAIL_THRESHOLD:=3}"
# Mặc định 5 phút: dài hơn một chu kỳ "chết — Docker dựng lại — chạy được vài phút" của
# container hết bộ nhớ, nên kiểu chập chờn đó không khép được đợt hỏng.
STABLE_MINUTES="${UPTIME_STABLE_MINUTES:-$(read_env UPTIME_STABLE_MINUTES)}"; : "${STABLE_MINUTES:=5}"
REMIND_MINUTES="${UPTIME_REMIND_MINUTES:-$(read_env UPTIME_REMIND_MINUTES)}"; : "${REMIND_MINUTES:=30}"
HEARTBEAT_URL="${UPTIME_HEARTBEAT_URL:-$(read_env UPTIME_HEARTBEAT_URL)}"
BACKEND_URL="${UPTIME_BACKEND_URL:-$(read_env UPTIME_BACKEND_URL)}"; : "${BACKEND_URL:=http://127.0.0.1:8081/actuator/health}"
FRONT_URL="${UPTIME_FRONT_URL:-$(read_env UPTIME_FRONT_URL)}"; : "${FRONT_URL:=http://127.0.0.1/api/health}"

# Giá trị gõ sai (chữ, số 0, để trống dấu cách) làm phép so sánh bên dưới luôn sai hoặc
# luôn đúng, tức là script vẫn chạy mỗi phút nhưng KHÔNG BAO GIỜ báo, hoặc báo mọi lúc —
# kiểu hỏng tệ nhất của một thứ sinh ra để báo động. Thà dừng ngay với lý do rõ ràng.
for setting in "UPTIME_FAIL_THRESHOLD=$FAIL_THRESHOLD" "UPTIME_STABLE_MINUTES=$STABLE_MINUTES" \
               "UPTIME_REMIND_MINUTES=$REMIND_MINUTES"; do
    case "${setting#*=}" in
        ''|*[!0-9]*|0) echo "${setting%%=*} phải là số nguyên dương, đang là '${setting#*=}'." >&2; exit 64 ;;
    esac
done

# Nằm trong thư mục cài đặt chứ không ở /tmp: sống qua lần khởi động lại máy (để còn báo
# "đã khôi phục"), và hai bản cài trên cùng một máy không giẫm lên trạng thái của nhau.
# health-summary.sh đọc last_run_at trong đây để biết cron này còn chạy hay không.
STATE_FILE="${UPTIME_STATE_FILE:-.uptime-state}"

# Lọc container theo thư mục cài đặt chứ không theo tên — cùng cách với health-summary.sh.
COMPOSE_DIR_LABEL="com.docker.compose.project.working_dir=$(pwd)"

# Backend khoẻ trả lời trong vài chục mili giây. Treo quá mức này thì với người dùng nó
# đã là sập, dù tiến trình vẫn còn đó.
PROBE_TIMEOUT_SECONDS=5

# Lần chạy đầu tiên chưa có mốc thời gian lần trước — nhìn lùi chừng này khi tìm sự kiện
# hết bộ nhớ.
FIRST_RUN_LOOKBACK_SECONDS=120

HTTP_OK="200"
HTTP_NO_RESPONSE="000"

# Các vấn đề phát hiện trong lần chạy này, nối trên MỘT dòng bằng "; " — mỗi sự kiện
# chiếm đúng một dòng trong file log, grep và đếm được.
PROBLEM_SEPARATOR="; "
NEWLINE=$'\n'
problems=""

add_problem() {
    problems="${problems}${problems:+$PROBLEM_SEPARATOR}$1"
}

report() {
    if [ "$VERBOSE" -eq 1 ]; then echo "$1"; fi
}

# In ra thân phản hồi, rồi mã HTTP trên dòng cuối. Không kết nối được thì mã là 000.
#   -k  bản cài nội bộ thường dùng chứng chỉ tự ký, và ta gọi qua 127.0.0.1 nên tên
#       trong chứng chỉ đằng nào cũng không khớp.
#   -L  cổng 80 của nginx chuyển hướng sang 443.
http_get() {
    curl -ksSL -m "$PROBE_TIMEOUT_SECONDS" -w '\n%{http_code}' "$1" 2>/dev/null || true
}

check_backend() {
    local response http_code body down_components
    response="$(http_get "$BACKEND_URL")"
    http_code="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$http_code" = "$HTTP_OK" ]; then
        report "Backend   ($BACKEND_URL): UP"
        return
    fi

    if [ -z "$http_code" ] || [ "$http_code" = "$HTTP_NO_RESPONSE" ]; then
        add_problem "Backend không phản hồi trong ${PROBE_TIMEOUT_SECONDS} giây ($BACKEND_URL)"
        return
    fi

    # Actuator trả 503 kèm trạng thái từng thành phần, dạng {"db":{"status":"DOWN",...
    # Nhặt tên những cái hỏng để người nhận biết ngay phải nhìn vào đâu.
    down_components="$(printf '%s' "$body" \
        | grep -oE '"[A-Za-z]+":\{"status":"(DOWN|OUT_OF_SERVICE)"' \
        | cut -d'"' -f2 | tr '\n' ' ' || true)"
    add_problem "Backend báo hỏng (HTTP ${http_code})${down_components:+, thành phần: ${down_components% }}"
}

check_front_door() {
    local response http_code body
    response="$(http_get "$FRONT_URL")"
    http_code="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ -z "$http_code" ] || [ "$http_code" = "$HTTP_NO_RESPONSE" ]; then
        add_problem "Cửa vào không phản hồi trong ${PROBE_TIMEOUT_SECONDS} giây ($FRONT_URL) — nginx chết hoặc treo, người dùng không vào được app"
        return
    fi

    if [ "$http_code" != "$HTTP_OK" ]; then
        add_problem "Cửa vào trả HTTP ${http_code} — nginx không chuyển được yêu cầu tới backend"
        return
    fi

    # /api/health trả 200 cả khi có thành phần hỏng; trạng thái nằm trong thân phản hồi.
    # Chỉ đọc `realtime` ở đây: cơ sở dữ liệu đã do phép thử backend báo, đọc lần nữa là
    # một sự cố ra hai dòng. Nhánh cuối bắt trường hợp cổng 80 thuộc về một web server
    # khác trả 200 cho mọi thứ — không có nó thì phép thử này sẽ "qua" mãi mãi.
    case "$body" in
        *'"realtime":"UP"'*)
            report "Cửa vào   ($FRONT_URL): UP, realtime UP" ;;
        *'"realtime":"DOWN"'*)
            add_problem "Máy chủ realtime (Centrifugo) không phản hồi — tin nhắn không tới tức thời" ;;
        *)
            add_problem "Cửa vào trả lời nhưng không phải từ backend ($FRONT_URL) — kiểm tra UPTIME_FRONT_URL" ;;
    esac
}

# Số lần tự khởi động lại của một service ở lần chạy trước, đọc từ chuỗi
# "backend:0,postgres:2,...". Không in gì nếu lần trước chưa có service đó.
restart_count_before() {
    local entry
    for entry in ${previous_restarts//,/ }; do
        if [ "${entry%%:*}" = "$1" ]; then
            echo "${entry#*:}"
            return
        fi
    done
}

# Service nào bị giết vì hết bộ nhớ kể từ mốc thời gian cho trước. Phải hỏi sự kiện của
# Docker: container vừa được dựng lại thì `inspect` đã xoá dấu vết OOM của lần chết trước.
# Docker chỉ giữ vài trăm sự kiện gần nhất, đủ cho khoảng một phút giữa hai lần chạy.
# `timeout` là bắt buộc — `docker events` mà treo thì cron chồng lên nhau mỗi phút.
oom_killed_services() {
    command -v timeout >/dev/null 2>&1 || return 0
    timeout "$PROBE_TIMEOUT_SECONDS" docker events --since "$1" --until "$(date +%s)" \
        --filter event=oom --filter "label=$COMPOSE_DIR_LABEL" \
        --format '{{index .Actor.Attributes "com.docker.compose.service"}}' 2>/dev/null || true
}

check_container_restarts() {
    local container_ids rows service count previous restarted="" oom_services
    # Không chạy được docker (thiếu quyền, chạy tay không sudo) thì giữ nguyên mốc cũ: mất
    # mốc là lần chạy sau không còn gì để so.
    current_restarts="$previous_restarts"
    command -v docker >/dev/null 2>&1 || return 0
    container_ids="$(docker ps -aq --filter "label=$COMPOSE_DIR_LABEL" 2>/dev/null)" || return 0
    [ -n "$container_ids" ] || return 0
    # shellcheck disable=SC2086  # cố ý tách từ: mỗi id là một tham số
    rows="$(docker inspect $container_ids \
        --format '{{index .Config.Labels "com.docker.compose.service"}}:{{.RestartCount}}' 2>/dev/null)" || return 0

    current_restarts=""
    while IFS=':' read -r service count; do
        [ -n "$service" ] || continue
        current_restarts="${current_restarts}${current_restarts:+,}${service}:${count}"
        previous="$(restart_count_before "$service")"
        # Chưa có mốc (lần chạy đầu, service mới) hay số giảm (container vừa được tạo lại khi
        # triển khai, Docker đếm lại từ 0) thì chỉ ghi mốc mới, không có gì để báo.
        if [ -n "$previous" ] && [ "$count" -gt "$previous" ]; then
            restarted="${restarted} ${service}"
        fi
    done <<< "$rows"

    if [ -z "$restarted" ]; then
        report "Container: không cái nào vừa tự khởi động lại"
        return
    fi

    oom_services=" $(oom_killed_services "${last_run_at:-$(( $(date +%s) - FIRST_RUN_LOOKBACK_SECONDS ))}" | tr '\n' ' ')"
    for service in $restarted; do
        case "$oom_services" in
            *" $service "*)
                add_problem "Container ${service} bị giết vì HẾT BỘ NHỚ rồi tự khởi động lại — nâng hạn mức MEM_* của nó trong .env rồi chạy: docker compose up -d" ;;
            *)
                add_problem "Container ${service} vừa chết rồi tự khởi động lại — xem: docker compose logs --tail 100 ${service}" ;;
        esac
    done
}

# Chỉ nhận giá trị toàn chữ số: file trạng thái hỏng (ghi dở, sửa tay) phải bị coi như
# không có, chứ không được làm phép tính bên dưới lỗi và giết script ở MỌI lần chạy sau.
read_state_number() {
    [ -f "$STATE_FILE" ] || return 0
    sed -n "s/^$1=\([0-9][0-9]*\)$/\1/p" "$STATE_FILE" | tail -n1
}

read_state_restarts() {
    [ -f "$STATE_FILE" ] || return 0
    sed -n 's/^restarts=\([A-Za-z0-9_.-]*:[0-9]*\(,[A-Za-z0-9_.-]*:[0-9]*\)*\)$/\1/p' "$STATE_FILE" | tail -n1
}

# Ghi ra file tạm rồi đổi tên: máy mất điện giữa chừng không để lại file viết dở.
save_state() {
    {
        printf 'last_run_at=%s\n' "$now"
        printf 'restarts=%s\n' "$current_restarts"
        printf 'fail_count=%s\n' "$fail_count"
        printf 'run_count=%s\n' "$run_count"
        printf 'ok_streak=%s\n' "$ok_streak"
        printf 'first_failed_at=%s\n' "$first_failed_at"
        printf 'last_failed_at=%s\n' "$last_failed_at"
        printf 'last_alert_at=%s\n' "$last_alert_at"
    } > "${STATE_FILE}.tmp"
    mv "${STATE_FILE}.tmp" "$STATE_FILE"
}

# Ghi một dòng vào nhật ký sự cố rồi gửi tới người vận hành. Trong tin gửi đi, mỗi vấn
# đề nằm trên một dòng riêng cho dễ đọc. Gửi lỗi (hay chưa cấu hình kênh nào) không được
# làm hỏng việc canh: lý do đã nằm trong log, lần nhắc sau sẽ thử gửi lại.
notify() {
    local headline="$1" details="$2"
    echo "$(date '+%Y-%m-%d %H:%M:%S') ${headline} — ${details}" >&2
    "$(dirname "$0")/send-alert.sh" "$headline" "${details//$PROBLEM_SEPARATOR/$NEWLINE}" || true
}

minutes_since() {
    echo $(( (now - $1) / 60 ))
}

# Giờ:phút của một mốc epoch. `date -d @` là của GNU (máy chủ), `date -r` của macOS.
clock() {
    date -d "@$1" '+%H:%M' 2>/dev/null || date -r "$1" '+%H:%M'
}

# "Hỏng liên tục" và "chập chờn" là hai bệnh khác nhau: một cái là dịch vụ chết hẳn, cái
# kia là chết đi sống lại (thường do hết bộ nhớ). Người nhận cần biết ngay là cái nào.
incident_pattern() {
    if [ "$fail_count" -eq "$run_count" ]; then
        echo "Hỏng liên tục ${fail_count} lần thử, từ $(clock "$first_failed_at")."
    else
        echo "Chập chờn: hỏng ${fail_count} trong ${run_count} lần thử, từ $(clock "$first_failed_at")."
    fi
}

close_incident() {
    fail_count=0; run_count=0; ok_streak=0
    first_failed_at=""; last_failed_at=""; last_alert_at=""
}

record_healthy_run() {
    report "Mọi phép thử đều qua."
    [ "$fail_count" -gt 0 ] || return 0
    run_count=$((run_count + 1))
    ok_streak=$((ok_streak + 1))
    if [ "$ok_streak" -lt "$STABLE_MINUTES" ]; then
        report "Đợt hỏng chưa khép: mới ổn ${ok_streak}/${STABLE_MINUTES} phút liền."
        return
    fi
    # Chỉ báo khôi phục cho đợt ĐÃ báo: đợt chưa tới ngưỡng thì không ai biết nó xảy ra,
    # báo "đã khôi phục" chỉ gây hoang mang.
    if [ -n "$last_alert_at" ]; then
        notify "ĐÃ KHÔI PHỤC sau $(( (last_failed_at - first_failed_at) / 60 + 1 )) phút" \
            "Hỏng từ $(clock "$first_failed_at") tới $(clock "$last_failed_at"), đã ổn định ${STABLE_MINUTES} phút liền."
    fi
    close_incident
}

record_failed_run() {
    if [ "$fail_count" -eq 0 ]; then
        first_failed_at="$now"
        run_count=0
    fi
    fail_count=$((fail_count + 1))
    run_count=$((run_count + 1))
    ok_streak=0
    last_failed_at="$now"
    report "HỎNG lần thứ ${fail_count} trong đợt (báo động từ lần ${FAIL_THRESHOLD}): ${problems}"

    [ "$fail_count" -ge "$FAIL_THRESHOLD" ] || return 0
    if [ -z "$last_alert_at" ]; then
        notify "SỰ CỐ" "${problems}${PROBLEM_SEPARATOR}$(incident_pattern)"
        last_alert_at="$now"
    elif [ "$(minutes_since "$last_alert_at")" -ge "$REMIND_MINUTES" ]; then
        notify "VẪN CHƯA KHÔI PHỤC sau $(minutes_since "$first_failed_at") phút" \
            "${problems}${PROBLEM_SEPARATOR}$(incident_pattern)"
        last_alert_at="$now"
    fi
}

# Báo "người canh còn sống" ra ngoài máy — ở MỌI lần chạy, kể cả khi dịch vụ đang hỏng:
# việc báo dịch vụ hỏng là của phần trên và của UptimeRobot, heartbeat chỉ trả lời câu
# hỏi "script này còn chạy không". Gọi lỗi thì không ghi log: sai địa chỉ sẽ thành 1440
# dòng mỗi ngày, trong khi chính dịch vụ bên ngoài đã báo vì không nhận được gì.
ping_heartbeat() {
    [ -n "$HEARTBEAT_URL" ] || return 0
    curl -fsS -m "$PROBE_TIMEOUT_SECONDS" --retry 2 -o /dev/null "$HEARTBEAT_URL" 2>/dev/null \
        || report "Không gọi được UPTIME_HEARTBEAT_URL"
}

now="$(date +%s)"
last_run_at="$(read_state_number last_run_at)"
previous_restarts="$(read_state_restarts)"
current_restarts="$previous_restarts"
fail_count="$(read_state_number fail_count)"; : "${fail_count:=0}"
first_failed_at="$(read_state_number first_failed_at)"
last_alert_at="$(read_state_number last_alert_at)"
# Ba trường dưới không có trong file trạng thái của bản script cũ — suy ra từ những gì có.
# Bản cũ xoá file ngay khi một lần thử qua, nên còn file là lần chạy vừa rồi đang hỏng.
run_count="$(read_state_number run_count)"; : "${run_count:=$fail_count}"
ok_streak="$(read_state_number ok_streak)"; : "${ok_streak:=0}"
last_failed_at="$(read_state_number last_failed_at)"
if [ "$fail_count" -gt 0 ]; then
    : "${first_failed_at:=$now}"
    : "${last_failed_at:=$now}"
fi

check_backend
check_front_door
check_container_restarts

if [ -z "$problems" ]; then
    record_healthy_run
else
    record_failed_run
fi

save_state
ping_heartbeat

[ -z "$problems" ] || exit 2
exit 0
