#!/usr/bin/env bash
# Feature 011 — Sticker Pack: seed asset lên MinIO + insert SQL idempotent.
#
# Usage: ./scripts/seed-stickers.sh
#
# Tiền đề:
# - `make up` đã chạy (MinIO + Postgres up).
# - Asset PNG/WebP/GIF (CC0 hoặc tự vẽ) đặt sẵn ở
#   `scripts/sticker-assets/<packSlug>/<sticker-name>.<ext>`.
# - Pack tự động đặt cover_url = sticker đầu tiên (alphabetical) trong pack.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Cho phép override để chạy trong container seed (asset mount ở path khác repo).
ASSETS_DIR="${ASSETS_DIR:-${REPO_ROOT}/scripts/sticker-assets}"

MINIO_ENDPOINT="${MINIO_ENDPOINT:-http://localhost:9000}"
MINIO_ALIAS="${MINIO_ALIAS:-local}"
MINIO_USER="${MINIO_ROOT_USER:-minioadmin}"
MINIO_PASSWORD="${MINIO_ROOT_PASSWORD:-minioadmin}"
BUCKET="${MINIO_BUCKET:-chat-attachments}"
PUBLIC_BASE_URL="${APP_STORAGE_PUBLIC_BASE_URL:-http://localhost:9000/${BUCKET}}"

PG_HOST="${POSTGRES_HOST:-localhost}"
PG_PORT="${POSTGRES_PORT:-5432}"
PG_DB="${POSTGRES_DB:-chat}"
PG_USER="${POSTGRES_USER:-chat}"
PG_PASS="${POSTGRES_PASSWORD:-chat}"

# Display name human-friendly cho mỗi slug. Mặc định = capitalize slug.
declare -A PACK_DISPLAY_NAME=(
  ["cuteness"]="Cuteness"
  ["mood"]="Mood"
  ["quick-reply"]="Trả lời nhanh"
  ["fluent-animals"]="Con vật 3D"
  ["fluent-faces"]="Biểu cảm 3D"
  ["fluent-fun"]="Cử chỉ & Party"
  ["be-hai-huoc"]="Bé Hài Hước"
)

# Thứ tự hiển thị pack trong picker (quyết định sort_order tăng dần). Pack có
# thư mục asset nhưng KHÔNG nằm trong danh sách này sẽ được thêm vào cuối (kèm
# cảnh báo) để không bỏ sót pack mới. Pack từng seed nhưng nay không còn asset
# (vd fluent-3d đã bỏ) sẽ bị ẩn (active=false) ở cuối script.
PACK_ORDER=(fluent-faces be-hai-huoc fluent-fun fluent-animals mood cuteness quick-reply)

log() { echo "[seed-stickers] $*"; }
fail() { echo "[seed-stickers][ERROR] $*" >&2; exit 1; }

# --- Pre-flight ---
command -v mc >/dev/null 2>&1 || fail "Chưa cài MinIO client 'mc'. Cài qua 'brew install minio/stable/mc' hoặc tham khảo https://min.io/docs/minio/linux/reference/minio-mc.html"
command -v psql >/dev/null 2>&1 || fail "Chưa cài psql client. 'brew install libpq && brew link --force libpq'"
command -v md5sum >/dev/null 2>&1 || command -v md5 >/dev/null 2>&1 || fail "Cần md5/md5sum để hash filename → sticker id"

curl -sf "${MINIO_ENDPOINT}/minio/health/live" >/dev/null \
  || fail "MinIO không reachable tại ${MINIO_ENDPOINT}. Đã chạy 'make up' chưa?"

mc alias set "${MINIO_ALIAS}" "${MINIO_ENDPOINT}" "${MINIO_USER}" "${MINIO_PASSWORD}" >/dev/null \
  || fail "Không set được mc alias '${MINIO_ALIAS}'"

mc mb --ignore-existing "${MINIO_ALIAS}/${BUCKET}" >/dev/null

# --- Sinh & exec SQL idempotent ---
PGPASSWORD="${PG_PASS}" psql -h "${PG_HOST}" -p "${PG_PORT}" -U "${PG_USER}" -d "${PG_DB}" -v ON_ERROR_STOP=1 <<'SQL' >/dev/null
SELECT 1; -- ping
SQL

# Helper: id 16-hex từ filepath (deterministic, idempotent)
hash16() {
  if command -v md5sum >/dev/null 2>&1; then
    printf "%s" "$1" | md5sum | cut -c1-16
  else
    printf "%s" "$1" | md5 -q | cut -c1-16
  fi
}

# Bổ sung vào cuối PACK_ORDER mọi thư mục asset chưa được liệt kê (pack mới thêm
# mà quên khai báo thứ tự) — tránh bỏ sót, vẫn seed được.
for pack_dir in "${ASSETS_DIR}"/*/; do
  [ -d "$pack_dir" ] || continue
  slug="$(basename "$pack_dir")"
  [ "$slug" = ".gitkeep" ] && continue
  listed=0
  for s in "${PACK_ORDER[@]}"; do [ "$s" = "$slug" ] && { listed=1; break; }; done
  if [ "$listed" -eq 0 ]; then
    log "CẢNH BÁO: pack '${slug}' chưa khai báo trong PACK_ORDER → thêm vào cuối"
    PACK_ORDER+=("$slug")
  fi
done

total_packs=0
total_stickers=0
seeded_pack_ids=()

for pack_slug in "${PACK_ORDER[@]}"; do
  pack_dir="${ASSETS_DIR}/${pack_slug}/"
  [ -d "$pack_dir" ] || { log "Bỏ qua '${pack_slug}' — không có thư mục asset"; continue; }

  # Bỏ qua pack rỗng (chỉ chứa .gitkeep hoặc không có file ảnh nào)
  shopt -s nullglob
  files=("${pack_dir}"*.png "${pack_dir}"*.webp "${pack_dir}"*.gif)
  shopt -u nullglob
  if [ ${#files[@]} -eq 0 ]; then
    log "Bỏ qua pack '${pack_slug}' — không có asset"
    continue
  fi

  pack_id="sp_$(hash16 "pack:${pack_slug}")"
  pack_name="${PACK_DISPLAY_NAME[$pack_slug]:-${pack_slug^}}"
  total_packs=$((total_packs + 1))
  seeded_pack_ids+=("$pack_id")

  # Upload + insert sticker
  sticker_rows=()
  cover_url=""
  sort_idx=0
  for asset in "${files[@]}"; do
    base="$(basename "$asset")"
    ext="${base##*.}"
    object_key="sticker/${pack_slug}/${base}"
    public_url="${PUBLIC_BASE_URL}/${object_key}"

    sticker_id="st_$(hash16 "sticker:${pack_slug}:${base}")"
    mime="image/${ext}"
    [ "$ext" = "jpg" ] && mime="image/jpeg"

    # Kích thước asset: dùng `identify` (ImageMagick) nếu có, fallback 256x256.
    if command -v identify >/dev/null 2>&1; then
      dims="$(identify -format "%w %h" "$asset" 2>/dev/null || echo "256 256")"
      width="${dims%% *}"
      height="${dims##* }"
    else
      width=256
      height=256
    fi

    log "Upload ${object_key} (mime=${mime}, ${width}x${height})"
    mc cp --quiet "$asset" "${MINIO_ALIAS}/${BUCKET}/${object_key}" >/dev/null

    [ -z "$cover_url" ] && cover_url="$public_url"

    sticker_rows+=("$(printf "  ('%s', '%s', %d, '%s', '%s', %d, %d, now())" \
      "$sticker_id" "$pack_id" "$sort_idx" "$public_url" "$mime" "$width" "$height")")
    sort_idx=$((sort_idx + 1))
    total_stickers=$((total_stickers + 1))
  done
  # Ghép các dòng VALUES bằng ",\n" (không để trailing comma → tránh syntax error).
  sticker_inserts=""
  for ridx in "${!sticker_rows[@]}"; do
    [ "$ridx" -gt 0 ] && sticker_inserts+=$',\n'
    sticker_inserts+="${sticker_rows[$ridx]}"
  done

  log "Insert pack '${pack_slug}' (${sort_idx} sticker)"
  PGPASSWORD="${PG_PASS}" psql -h "${PG_HOST}" -p "${PG_PORT}" -U "${PG_USER}" -d "${PG_DB}" -v ON_ERROR_STOP=1 >/dev/null <<SQL
INSERT INTO sticker_packs (id, slug, name, cover_url, sort_order, active, version, created_at)
VALUES ('${pack_id}', '${pack_slug}', '${pack_name}', '${cover_url}', ${total_packs}, true, 1, now())
ON CONFLICT (id) DO UPDATE SET
  slug = EXCLUDED.slug,
  name = EXCLUDED.name,
  cover_url = EXCLUDED.cover_url,
  sort_order = EXCLUDED.sort_order,
  active = true;

INSERT INTO stickers (id, pack_id, sort_order, url, mime, width, height, created_at)
VALUES
${sticker_inserts}
ON CONFLICT (id) DO UPDATE SET
  pack_id = EXCLUDED.pack_id,
  sort_order = EXCLUDED.sort_order,
  url = EXCLUDED.url,
  mime = EXCLUDED.mime,
  width = EXCLUDED.width,
  height = EXCLUDED.height;
SQL

done

# Ẩn (soft-disable) các pack từng seed nhưng nay không còn asset — vd fluent-3d
# đã bỏ. KHÔNG xoá row để tin nhắn cũ dùng sticker đó vẫn render; chỉ active=false
# nên catalog (findByActiveTrue...) ẩn khỏi picker. Idempotent.
if [ ${#seeded_pack_ids[@]} -gt 0 ]; then
  ids_csv=""
  for pid in "${seeded_pack_ids[@]}"; do ids_csv+="'${pid}',"; done
  ids_csv="${ids_csv%,}"
  PGPASSWORD="${PG_PASS}" psql -h "${PG_HOST}" -p "${PG_PORT}" -U "${PG_USER}" -d "${PG_DB}" -v ON_ERROR_STOP=1 >/dev/null <<SQL
UPDATE sticker_packs SET active = false WHERE id NOT IN (${ids_csv}) AND active = true;
SQL
  log "Đã ẩn pack không còn asset (nếu có)"
fi

# Mở quyền đọc công khai CHỈ cho prefix `sticker/`. Catalog sticker trả URL
# TĨNH không ký (StickerService trả cột `url` thô), trong khi bucket
# chat-attachments tắt anonymous (chỉ file đính kèm dùng presigned URL). Không
# set thì MinIO trả 403 → ảnh sticker hỏng dù DB đã seed. Idempotent.
if mc anonymous set download "${MINIO_ALIAS}/${BUCKET}/sticker" >/dev/null 2>&1; then
  log "Đã mở public-read cho prefix sticker/ trên bucket ${BUCKET}"
else
  log "CẢNH BÁO: không set được anonymous cho prefix sticker/ — ảnh có thể 403"
fi

log "Hoàn tất: ${total_packs} pack, ${total_stickers} sticker."
