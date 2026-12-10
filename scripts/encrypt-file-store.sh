#!/usr/bin/env bash
# Mã hoá kho tệp (MinIO) khi lưu trên đĩa — feature 048, User Story 4. Chạy từ thư mục cài đặt.
#
#   sudo ./scripts/encrypt-file-store.sh
#
# Làm hai việc, chạy lại lúc nào cũng an toàn:
#   1. Bật mã hoá mặc định cho bucket tệp đính kèm và avatar: mọi tệp MỚI được MinIO mã hoá
#      trước khi ghi xuống đĩa (SSE-S3, khoá MINIO_KMS_SECRET_KEY trong .env).
#   2. Mã hoá lại TẠI CHỖ các tệp có sẵn chưa mã hoá (chép đè chính nó). Tệp đã mã hoá bị bỏ
#      qua, nên ngắt giữa chừng rồi chạy lại chỉ làm nốt phần còn lại.
#
# Người dùng không thấy khác biệt gì: MinIO tự giải mã khi tải về, đường dẫn và tên tệp giữ nguyên.
#
# CẢNH BÁO: MẤT hoặc ĐỔI MINIO_KMS_SECRET_KEY là mất MỌI tệp đã mã hoá. Khoá nằm trong .env,
# được sao lưu (đã mã hoá) trong gói cấu hình của mỗi bản sao lưu.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/mc-helper.sh
source "$SCRIPT_DIR/lib/mc-helper.sh"

PROGRESS_EVERY=100
SSE_METADATA_MARKER='X-Amz-Server-Side-Encryption'

die() { echo "LỖI: $*" >&2; exit 1; }

[ -f .env ] || die "không thấy .env. Chạy từ thư mục cài đặt (ví dụ: cd /opt/app-chat)."

read_env() {
  sed -n "s/^[[:space:]]*$1=//p" .env | tail -n1 | sed -e 's/^"//' -e 's/"$//'
}

# Đặt KEY=VALUE, giữ nguyên quyền và chủ sở hữu của .env (ghi đè nội dung, không mv).
set_env() {
  local updated
  updated="$(mktemp)"
  grep -v "^[[:space:]]*$1=" .env > "$updated" || true
  printf '%s=%s\n' "$1" "$2" >> "$updated"
  cat "$updated" > .env
  rm -f -- "$updated"
}

MINIO_ROOT_USER="$(read_env MINIO_ROOT_USER)"; : "${MINIO_ROOT_USER:=minioadmin}"
MINIO_ROOT_PASSWORD="$(read_env MINIO_ROOT_PASSWORD)"; : "${MINIO_ROOT_PASSWORD:=minioadmin}"
MINIO_BUCKET="$(read_env MINIO_BUCKET)"; : "${MINIO_BUCKET:=chat-attachments}"
APP_AVATAR_BUCKET="$(read_env APP_AVATAR_BUCKET)"; : "${APP_AVATAR_BUCKET:=avatars}"
MINIO_NETWORK="$(read_env MINIO_NETWORK)"; : "${MINIO_NETWORK:=app-chat_default}"

[ -n "$(read_env MINIO_KMS_SECRET_KEY)" ] || die "chưa có MINIO_KMS_SECRET_KEY trong .env.
       Sinh khoá (CHỈ một lần, không bao giờ đổi):
         echo \"MINIO_KMS_SECRET_KEY=vivichat-key:\$(openssl rand -base64 32)\" | sudo tee -a .env
       rồi nạp vào MinIO: sudo docker compose -f docker-compose.prod.yml up -d minio"

trap mc_helper_stop EXIT
mc_helper_start

# Khoá có trong .env nhưng container MinIO chạy từ trước khi thêm khoá thì chưa nạp — bật mã
# hoá mặc định lúc đó sẽ làm MỌI lần tải lên bị từ chối.
if ! mc_helper admin kms key status local >/dev/null 2>&1; then
  die "MinIO chưa nạp khoá mã hoá. Chạy: sudo docker compose -f docker-compose.prod.yml up -d minio
       rồi chạy lại script này."
fi

echo "==> Bật mã hoá mặc định cho tệp mới..."
for bucket in "$MINIO_BUCKET" "$APP_AVATAR_BUCKET"; do
  mc_helper encrypt set sse-s3 "local/$bucket" >/dev/null
  echo "    ✓ $bucket"
done
set_env MINIO_ENCRYPT_AT_REST 1

is_encrypted() {
  mc_helper stat --json "local/$1" 2>/dev/null | grep -q "$SSE_METADATA_MARKER"
}

# Chép đè chính object với --enc-s3: MinIO đọc bản dạng rõ, ghi bản mã hoá thay thế. Giữ
# nguyên Content-Type và metadata khác.
encrypt_in_place() {
  local bucket="$1" key="$2"
  mc_helper cp --quiet --enc-s3 "local/$bucket" "local/$bucket/$key" "local/$bucket/$key" >/dev/null
}

encrypt_existing_objects() {
  local bucket="$1" objects total key etag checked=0 encrypted_now=0 failed=0
  objects="$(mktemp)"
  mc_helper_list_objects "$bucket" > "$objects"
  total="$(wc -l < "$objects" | tr -d '[:space:]')"
  echo "==> $bucket: kiểm $total tệp..."
  while IFS=$'\t' read -r key etag; do
    [ -n "$key" ] || continue
    checked=$((checked + 1))
    if ! is_encrypted "$bucket/$key"; then
      if encrypt_in_place "$bucket" "$key"; then
        encrypted_now=$((encrypted_now + 1))
      else
        # Tệp vừa bị xoá giữa chừng, hoặc lỗi thoáng qua — chạy lại script sẽ thử lại.
        failed=$((failed + 1))
        echo "    ! không mã hoá được $bucket/$key"
      fi
    fi
    if [ $((checked % PROGRESS_EVERY)) -eq 0 ]; then
      echo "    … $checked/$total"
    fi
  done < "$objects"
  rm -f -- "$objects"
  echo "    ✓ $bucket: $checked tệp đã kiểm, $encrypted_now tệp vừa mã hoá, $failed lỗi"
  [ "$failed" -eq 0 ]
}

all_ok=0
encrypt_existing_objects "$MINIO_BUCKET" || all_ok=1
encrypt_existing_objects "$APP_AVATAR_BUCKET" || all_ok=1

echo
if [ "$all_ok" -eq 0 ]; then
  echo "==> Xong: mọi tệp trong kho đã được mã hoá khi lưu."
  # Chép đè để lại bản dạng rõ cũ trong thùng rác nội bộ của MinIO (.minio.sys/tmp/.trash)
  # cho tới khi nó tự dọn nền. Khởi động lại MinIO dọn ngay (đã kiểm chứng).
  echo "    Bản dạng rõ cũ còn nằm trong thùng rác nội bộ của MinIO tới khi được dọn. Dọn ngay"
  echo "    (tải tệp gián đoạn vài giây): sudo docker compose -f docker-compose.prod.yml restart minio"
else
  echo "==> Còn tệp chưa mã hoá được (xem dòng '!' ở trên). Chạy lại script để làm nốt." >&2
fi
exit "$all_ok"
