#!/usr/bin/env bash
# Giám sát tài nguyên VPS TRONG lúc chạy load test. CHẠY TRÊN VPS (song song với
# k6 chạy ở máy khác). Với máy RAM nhỏ (2GB), đây là phần QUAN TRỌNG NHẤT — điểm
# gãy là RAM/swap/OOM, mà k6 phía client không nhìn thấy.
#
# Dùng:  ./monitor-vps.sh [INTERVAL_GIÂY] [LOG_FILE]
#   mặc định: 2 giây/lần, ghi ra vps-monitor-<ts>.log
#
# Đọc kết quả:
#   - "mem avail" tụt gần 0 hoặc "swap used" tăng dần → RAM cạn, sắp nghẽn/sập.
#   - docker stats: cột MEM% của container nào chạm ~100% → nguy cơ OOM-kill.
#   - Sau test, kiểm tra container có bị kill không:  docker ps -a | grep -i exit
#     và:  dmesg | grep -i 'killed process'   (dấu hiệu OOM-killer ra tay).
set -u

INTERVAL="${1:-2}"
TS="$(date +%Y%m%d-%H%M%S)"
LOG="${2:-vps-monitor-${TS}.log}"

echo "==> Giám sát VPS mỗi ${INTERVAL}s → $LOG (Ctrl-C để dừng)"
echo "timestamp,mem_used_mb,mem_avail_mb,swap_used_mb,load1,cpu_idle_pct" | tee "$LOG"

trap 'echo "==> Dừng giám sát. Log: $LOG"; exit 0' INT

while true; do
  NOW="$(date +%H:%M:%S)"

  # RAM + swap (MB).
  read -r MEM_USED MEM_AVAIL < <(free -m | awk '/^Mem:/ {print $3, $7}')
  SWAP_USED="$(free -m | awk '/^Swap:/ {print $3}')"

  # Load average 1 phút.
  LOAD1="$(awk '{print $1}' /proc/loadavg)"

  # CPU idle % (đọc nhanh từ top batch).
  CPU_IDLE="$(top -bn1 2>/dev/null | awk -F',' '/Cpu\(s\)/ {for(i=1;i<=NF;i++) if($i ~ /id/){gsub(/[^0-9.]/,"",$i); print $i}}' | head -1)"
  CPU_IDLE="${CPU_IDLE:-NA}"

  LINE="${NOW},${MEM_USED},${MEM_AVAIL},${SWAP_USED},${LOAD1},${CPU_IDLE}"
  echo "$LINE" | tee -a "$LOG"

  # Cảnh báo sớm khi RAM khả dụng < 100MB.
  if [ "${MEM_AVAIL:-9999}" -lt 100 ] 2>/dev/null; then
    echo "   ⚠️  RAM khả dụng chỉ còn ${MEM_AVAIL}MB — sắp nghẽn/OOM!" | tee -a "$LOG"
  fi

  # Snapshot RAM/CPU từng container (nếu có docker).
  if command -v docker >/dev/null 2>&1; then
    docker stats --no-stream --format '   [container] {{.Name}}: cpu={{.CPUPerc}} mem={{.MemUsage}} ({{.MemPerc}})' 2>/dev/null | tee -a "$LOG"
  fi

  sleep "$INTERVAL"
done
