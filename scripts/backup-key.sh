#!/usr/bin/env bash
# Quản lý khoá mã hoá bản sao lưu (feature 048). Chạy từ thư mục cài đặt (nơi có .env).
#
#   sudo ./scripts/backup-key.sh init [--out DIR]      # tạo khoá lần đầu
#   sudo ./scripts/backup-key.sh rotate [--out DIR]    # thay khoá (bản cũ vẫn mở bằng khoá cũ)
#   sudo ./scripts/backup-key.sh status                # khoá hiện tại, số bản theo từng khoá
#   sudo ./scripts/backup-key.sh purge-plaintext       # xoá các bản sao lưu dạng rõ cũ
#
# Mô hình khoá tách đôi (spec FR-003): máy chủ chỉ giữ phần MÃ HOÁ (recipient age1… trong
# .env). Phần GIẢI MÃ được khoá ngay bằng mật khẩu của người giữ khoá thành một file
# backup-key-<key-id>.age, người đó chép ra ngoài máy chủ (USB, két, trình quản lý mật khẩu),
# rồi script xoá nó khỏi máy chủ. Kẻ chiếm được máy chủ vì vậy không mở được bản sao lưu cũ.
#
# Không lệnh nào in khoá hay mật khẩu ra màn hình/log (FR-008). Khoá giải mã dạng rõ chỉ nằm
# trong bộ nhớ của script, đi thẳng qua ống vào `age -p` — không chạm đĩa.
#
# Tuỳ chọn chung: --backups DIR (mặc định ./backups).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/backup-crypto.sh
source "$SCRIPT_DIR/lib/backup-crypto.sh"

CONFIRM_KEY_STORED='DA CAT KHOA'
CONFIRM_PURGE='XOA BAN RO'
ENV_FILE=".env"

die() { echo "LỖI: $*" >&2; exit 1; }

COMMAND="${1:-}"
[ $# -gt 0 ] && shift
OUT_DIR="."
BACKUP_DIR="./backups"
while [ $# -gt 0 ]; do
  case "$1" in
    --out)     OUT_DIR="${2:?--out cần thư mục}"; shift ;;
    --backups) BACKUP_DIR="${2:?--backups cần thư mục}"; shift ;;
    *)         die "không hiểu tham số '$1'. Xem: $0 --help" ;;
  esac
  shift
done

# ------------------------------------------------------------------ .env

# Không `source` .env: giá trị cron trong đó không đặt trong nháy (APP_AVATAR_GC_CRON=0 0 * * * *).
read_env() {
  [ -f "$ENV_FILE" ] || return 0
  sed -n "s/^[[:space:]]*$1=//p" "$ENV_FILE" | tail -n1 | sed -e 's/^"//' -e 's/"$//'
}

# Đặt KEY=VALUE trong .env, thay dòng cũ nếu có. Ghi đè NỘI DUNG (cat >) thay vì mv file mới:
# giữ nguyên chủ sở hữu và quyền 600 của .env.
set_env() {
  local key="$1" value="$2" updated
  updated="$(mktemp)"
  grep -v "^[[:space:]]*${key}=" "$ENV_FILE" > "$updated" || true
  printf '%s=%s\n' "$key" "$value" >> "$updated"
  cat "$updated" > "$ENV_FILE"
  rm -f -- "$updated"
}

record_key_history() {
  mkdir -p "$BACKUP_DIR"
  printf '%s\t%s\t%s\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$1" "$2" "${SUDO_USER:-$(id -un)}" \
    >> "$BACKUP_DIR/key-history.log"
}

# ------------------------------------------------------------------ init / rotate

# Đường dẫn tuyệt đối, không cần realpath (không có sẵn trên mọi bản macOS).
absolute_dir() { (cd "$1" && pwd -P); }

# File khoá nằm trong thư mục cài đặt thì bị sao lưu cùng .env và đồng bộ ra ngoài cạnh chính
# những bản nó mở được — phải xoá khỏi máy chủ khi người giữ khoá đã cất xong.
is_inside_install_dir() {
  local dir install
  dir="$(absolute_dir "$1")"
  install="$(pwd -P)"
  case "$dir/" in "$install/"*) return 0 ;; *) return 1 ;; esac
}

print_custody_instructions() {
  local key_file="$1"
  cat <<EOF

==> Đã tạo file khoá giải mã (đã khoá bằng mật khẩu):
      $key_file

    NGƯỜI GIỮ KHOÁ làm NGAY bây giờ, trước khi trả lời câu hỏi bên dưới:
      1. Chép file trên ra ÍT NHẤT HAI nơi ngoài máy chủ (USB cất két, trình quản lý mật khẩu
         của công ty…). Ví dụ từ máy của bạn:  scp <máy chủ>:$key_file .
      2. Cất mật khẩu vừa nhập ở nơi KHÁC với file khoá.
      3. Thiếu file HOẶC thiếu mật khẩu thì KHÔNG AI — kể cả quản trị viên — mở được bản sao lưu.

EOF
}

confirm_key_stored() {
  local answer
  printf 'Đã cất file khoá và mật khẩu ra ngoài máy chủ? Gõ đúng "%s" để kích hoạt khoá: ' "$CONFIRM_KEY_STORED"
  read -r answer || true
  [ "$answer" = "$CONFIRM_KEY_STORED" ]
}

create_key() {
  local action="$1"
  crypto_require_age || exit 1
  [ -f "$ENV_FILE" ] || die "không thấy $ENV_FILE. Chạy từ thư mục cài đặt (ví dụ: cd /opt/app-chat)."
  [ -d "$OUT_DIR" ] || die "không thấy thư mục '$OUT_DIR'."

  local previous_id
  previous_id="$(read_env BACKUP_KEY_ID)"
  if [ "$action" = init ] && [ -n "$(read_env BACKUP_AGE_RECIPIENT)" ]; then
    die "đã có khoá sao lưu (key-id ${previous_id:-?}). Muốn thay khoá: $0 rotate"
  fi
  if [ "$action" = rotate ] && [ -z "$(read_env BACKUP_AGE_RECIPIENT)" ]; then
    die "chưa có khoá sao lưu để thay. Tạo khoá: $0 init"
  fi

  # Khoá giải mã chỉ nằm trong biến, rồi đi thẳng qua ống vào `age -p`.
  local identity recipient key_id key_file
  identity="$(age-keygen 2>/dev/null)"
  recipient="$(printf '%s\n' "$identity" | age-keygen -y)"
  key_id="$(crypto_key_id "$recipient")"
  key_file="$(absolute_dir "$OUT_DIR")/backup-key-${key_id}.age"

  echo "==> Đặt mật khẩu cho khoá giải mã (người giữ khoá nhập; để trống thì age tự sinh"
  echo "    một cụm mật khẩu mạnh và in ra — chép lại ngay):"
  if ! printf '%s\n' "$identity" | age -p -o "$key_file.partial"; then
    rm -f -- "$key_file.partial"
    die "không tạo được file khoá. Chưa thay đổi gì."
  fi
  identity=""
  mv "$key_file.partial" "$key_file"
  chmod 600 "$key_file"

  print_custody_instructions "$key_file"
  if ! confirm_key_stored; then
    if is_inside_install_dir "$OUT_DIR"; then rm -f -- "$key_file"; fi
    die "chưa xác nhận đã cất khoá — KHÔNG kích hoạt khoá mới, sao lưu vẫn dùng ${previous_id:-dạng rõ}."
  fi

  set_env BACKUP_AGE_RECIPIENT "$recipient"
  set_env BACKUP_KEY_ID "$key_id"
  record_key_history "$action" "$key_id"

  if is_inside_install_dir "$OUT_DIR"; then
    rm -f -- "$key_file"
    echo "==> Đã xoá file khoá khỏi máy chủ (nó nằm trong thư mục cài đặt)."
  else
    echo "!!  File khoá vẫn ở $key_file — xoá nó khỏi máy chủ sau khi đã chép đi."
  fi

  echo "==> Khoá $key_id đã kích hoạt. Bản sao lưu từ lần chạy tới trở đi được mã hoá."
  if [ "$action" = rotate ]; then
    echo "    Bản cũ (key-id $previous_id) vẫn mở bằng file khoá cũ — GIỮ file đó tới khi các bản cũ hết hạn."
  fi
  echo "    Kiểm thử ngay (cần file khoá vừa cất): sudo ./scripts/backup-prod.sh && sudo ./scripts/restore-prod.sh --key <file khoá>"
}

# ------------------------------------------------------------------ status

count_sets_by_key_id() {
  local manifest
  for manifest in "$BACKUP_DIR"/manifest_*.txt; do
    [ -e "$manifest" ] || continue
    crypto_manifest_key_id "$manifest"
    echo
  done | sort | uniq -c | sed 's/^/      /'
}

# Bản dạng rõ: dump/cấu hình .gz, snapshot minio_*, bản mirror minio_live, và gói full_*.tar
# không có manifest đi kèm (gói của bản mã hoá luôn có manifest cùng <TS>).
list_plaintext_items() {
  local entry name ts
  for entry in "$BACKUP_DIR"/pg_*.sql.gz "$BACKUP_DIR"/config_*.tar.gz "$BACKUP_DIR"/minio_* \
               "$BACKUP_DIR"/full_*.tar; do
    [ -e "$entry" ] || continue
    name="$(basename "$entry")"
    case "$name" in
      full_*.tar)
        ts="${name#full_}"; ts="${ts%.tar}"
        [ -f "$BACKUP_DIR/manifest_${ts}.txt" ] && continue ;;
    esac
    printf '%s\n' "$name"
  done
}

show_status() {
  local recipient key_id created
  recipient="$(read_env BACKUP_AGE_RECIPIENT)"
  key_id="$(read_env BACKUP_KEY_ID)"
  echo "Khoá sao lưu"
  if [ -z "$recipient" ]; then
    echo "  ✗ CHƯA có khoá — bản sao lưu đang ở DẠNG RÕ. Tạo khoá: sudo $0 init"
  else
    [ -n "$key_id" ] || key_id="$(crypto_key_id "$recipient")"
    created="$(awk -F'\t' -v id="$key_id" '$3 == id { line = $1 "  (" $2 ", bởi " $4 ")" } END { print line }' \
      "$BACKUP_DIR/key-history.log" 2>/dev/null || true)"
    echo "  ✓ key-id hiện tại: $key_id"
    echo "    tạo lúc        : ${created:-không rõ (không có trong key-history.log)}"
  fi
  echo
  echo "Bản sao lưu mã hoá theo khoá ($BACKUP_DIR):"
  local by_key
  by_key="$(count_sets_by_key_id)"
  if [ -n "$by_key" ]; then echo "$by_key"; else echo "      (chưa có)"; fi
  echo
  local plaintext_count
  plaintext_count="$(list_plaintext_items | wc -l | tr -d '[:space:]')"
  echo "Bản dạng rõ còn lại: $plaintext_count mục"
  if [ "$plaintext_count" -gt 0 ]; then echo "  Xoá: sudo $0 purge-plaintext"; fi
}

# ------------------------------------------------------------------ purge-plaintext

purge_plaintext() {
  local backup_abs items answer name
  [ -d "$BACKUP_DIR" ] || die "không thấy thư mục sao lưu '$BACKUP_DIR'."
  backup_abs="$(absolute_dir "$BACKUP_DIR")"
  items="$(list_plaintext_items)"
  if [ -z "$items" ]; then
    echo "Không còn bản sao lưu dạng rõ nào trong $BACKUP_DIR."
    return 0
  fi
  if [ -z "$(read_env BACKUP_AGE_RECIPIENT)" ]; then
    die "chưa có khoá sao lưu — xoá bản dạng rõ lúc này là xoá MỌI bản sao lưu. Tạo khoá trước: sudo $0 init"
  fi

  echo "Các bản sao lưu DẠNG RÕ sẽ bị xoá vĩnh viễn khỏi $backup_abs:"
  printf '%s\n' "$items" | sed 's/^/  /'
  echo
  printf 'Gõ đúng "%s" để xoá: ' "$CONFIRM_PURGE"
  read -r answer || true
  [ "$answer" = "$CONFIRM_PURGE" ] || die "đã huỷ, không xoá gì."

  while IFS= read -r name; do
    [ -n "$name" ] || continue
    rm -rf -- "${backup_abs:?}/${name:?}"
  done <<< "$items"
  echo "==> Đã xoá $(printf '%s\n' "$items" | wc -l | tr -d '[:space:]') mục trên máy chủ."
  echo "    Đích đồng bộ ngoài máy chủ (NAS/cloud) KHÔNG bị đụng tới — tự xoá ở đó các file"
  echo "    pg_*.sql.gz, config_*.tar.gz, thư mục minio_* và full_*.tar không có manifest đi kèm."
}

case "$COMMAND" in
  init)            create_key init ;;
  rotate)          create_key rotate ;;
  status)          show_status ;;
  purge-plaintext) purge_plaintext ;;
  -h|--help|"")    sed -n '2,17p' "$0" ;;
  *)               die "lệnh không hợp lệ '$COMMAND'. Xem: $0 --help" ;;
esac
