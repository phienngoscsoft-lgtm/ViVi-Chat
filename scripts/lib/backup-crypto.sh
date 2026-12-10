# shellcheck shell=bash
# Phần dùng chung của sao lưu mã hoá (feature 048) cho backup-prod.sh, restore-prod.sh,
# backup-key.sh và check-protection.sh. Cả bốn phải hiểu CÙNG một định nghĩa key ID và
# CÙNG một định dạng manifest — chép ra bốn nơi là sớm muộn lệch nhau.
#
# File này chỉ khai báo hàm và hằng, không chạy gì khi được `source`.
#
# Mô hình khoá (research R1): máy chủ chỉ giữ recipient `age1…` (mã hoá được, KHÔNG giải mã
# được). Khoá giải mã do người giữ khoá cất ngoài máy chủ, khoá thêm bằng mật khẩu.

BACKUP_MANIFEST_MAGIC='# vivichat-backup v1 encrypted'
BACKUP_KEY_ID_LENGTH=12
# Tiền tố dòng khoá bí mật age. Thấy chuỗi này trong thư mục cài đặt/sao lưu nghĩa là khoá
# giải mã đang nằm trên máy chủ — đúng thứ mô hình khoá tách đôi cấm.
# Khoá X25519 là AGE-SECRET-KEY-1…, khoá lai hậu lượng tử (age >= 1.3) là AGE-SECRET-KEY-PQ-1….
AGE_SECRET_KEY_PREFIX='AGE-SECRET-KEY-'
AGE_ENCRYPTED_FILE_HEADER='age-encryption.org/v1'

crypto_require_age() {
  if command -v age >/dev/null 2>&1 && command -v age-keygen >/dev/null 2>&1; then
    return 0
  fi
  echo "LỖI: cần công cụ mã hoá 'age'. Cài: sudo apt install -y age" >&2
  return 1
}

# Hợp lệ = age chịu mã hoá cho nó. Không tự kiểm bằng regex: age >= 1.3 sinh khoá lai hậu
# lượng tử (age1pq1…, dài ~1.900 ký tự) bên cạnh khoá X25519 cổ điển (age1…, 62 ký tự), và
# phiên bản sau có thể thêm loại khác — để chính age phán xử.
crypto_valid_recipient() {
  local recipient="${1:-}"
  [[ "$recipient" == age1* ]] || return 1
  printf '' | age -r "$recipient" >/dev/null 2>&1
}

crypto_sha256_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | cut -d' ' -f1
  else
    shasum -a 256 | cut -d' ' -f1
  fi
}

crypto_sha256_file() {
  crypto_sha256_stdin < "$1"
}

crypto_file_size() {
  wc -c < "$1" | tr -d '[:space:]'
}

# Key ID: 12 hex đầu của sha256(recipient) — đủ để phân biệt các thế hệ khoá, không lộ gì.
crypto_key_id() {
  printf '%s' "$1" | crypto_sha256_stdin | cut -c1-"$BACKUP_KEY_ID_LENGTH"
}

# Key ID ghi trong dòng đầu manifest, hoặc rỗng nếu manifest không đúng định dạng.
crypto_manifest_key_id() {
  local header
  header="$(head -n1 "$1")"
  [[ "$header" == "$BACKUP_MANIFEST_MAGIC"* ]] || return 0
  header="${header#*key-id=}"
  printf '%s' "${header%% *}"
}

# Ghi manifest cho bản sao lưu <ts> trong <dir>: hash + kích thước của MỌI file mã hoá.
# Hash kho tệp lấy từ chỉ mục của mirror (đã tính lúc mã hoá), không băm lại cả kho mỗi đêm.
#   crypto_manifest_write <dir> <ts> <key_id> <index_dir> <bucket>...
crypto_manifest_write() {
  local dir="$1" ts="$2" key_id="$3" index_dir="$4"
  shift 4
  local manifest="$dir/manifest_${ts}.txt"
  local component bucket key etag sha size
  {
    printf '%s key-id=%s created=%s\n' "$BACKUP_MANIFEST_MAGIC" "$key_id" "$ts"
    for component in "pg_${ts}.sql.gz.age" "config_${ts}.tar.gz.age"; do
      printf '%s  %s  %s\n' "$(crypto_sha256_file "$dir/$component")" \
        "$(crypto_file_size "$dir/$component")" "$component"
    done
    for bucket in "$@"; do
      [ -f "$index_dir/$bucket.tsv" ] || continue
      while IFS=$'\t' read -r key etag sha size; do
        [ -n "$key" ] || continue
        printf '%s  %s  %s\n' "$sha" "$size" "minioenc_${ts}/${bucket}/${key}.age"
      done < "$index_dir/$bucket.tsv"
    done
  } > "$manifest.partial"
  mv "$manifest.partial" "$manifest"
}

# Kiểm bản sao lưu mã hoá theo manifest, không cần khoá (FR-006, FR-012).
#   quick — băm lại pg/config; kho tệp chỉ kiểm có mặt + đủ số lượng (chạy sau mỗi lần sao lưu)
#   full  — băm lại mọi file (trước khi khôi phục/diễn tập, và lịch hằng tháng)
# In từng mục sai ra stderr; trả về 0 khi toàn vẹn.
crypto_manifest_verify() {
  local dir="$1" ts="$2" level="$3"
  local manifest="$dir/manifest_${ts}.txt"
  local failures=0 expected_files=0 actual_files sha size path

  if [ ! -f "$manifest" ] || [ -z "$(crypto_manifest_key_id "$manifest")" ]; then
    echo "    ✗ thiếu hoặc hỏng manifest_${ts}.txt" >&2
    return 1
  fi

  while read -r sha size path; do
    [ -n "$path" ] || continue
    if [ ! -f "$dir/$path" ]; then
      echo "    ✗ thiếu $path" >&2
      failures=$((failures + 1))
      continue
    fi
    case "$path" in minioenc_*) expected_files=$((expected_files + 1)) ;; esac
    if [ "$level" = "full" ] || [[ "$path" != minioenc_* ]]; then
      if [ "$(crypto_file_size "$dir/$path")" != "$size" ] \
         || [ "$(crypto_sha256_file "$dir/$path")" != "$sha" ]; then
        echo "    ✗ $path đã bị sửa hoặc hỏng" >&2
        failures=$((failures + 1))
      fi
    fi
  done < <(tail -n +2 "$manifest")

  # File thừa trong snapshot cũng là dấu hiệu bị chen vào — khôi phục sẽ nạp cả nó.
  actual_files=0
  if [ -d "$dir/minioenc_${ts}" ]; then
    actual_files="$(find "$dir/minioenc_${ts}" -type f | wc -l | tr -d '[:space:]')"
  fi
  if [ "$actual_files" != "$expected_files" ]; then
    echo "    ✗ kho tệp có $actual_files file, manifest ghi $expected_files" >&2
    failures=$((failures + 1))
  fi

  [ "$failures" -eq 0 ]
}

# Đưa khoá giải mã về dạng dùng được, trong thư mục tạm <tmpdir> (phải là 0700, do người gọi
# xoá khi thoát). Nhận file `backup-key-<id>.age` (age hỏi mật khẩu trên terminal) hoặc file
# identity dạng rõ (chỉ dùng cho kiểm thử). In ra đường dẫn identity.
crypto_identity_from_file() {
  local source="$1" tmpdir="$2"
  local identity="$tmpdir/identity"
  [ -f "$source" ] || { echo "LỖI: không thấy file khoá '$source'." >&2; return 1; }

  if [ "$(head -c ${#AGE_ENCRYPTED_FILE_HEADER} "$source")" = "$AGE_ENCRYPTED_FILE_HEADER" ]; then
    echo "==> Nhập mật khẩu của khoá giải mã (người giữ khoá):" >&2
    (umask 077 && age -d -o "$identity" "$source") || {
      echo "LỖI: sai mật khẩu hoặc file khoá hỏng." >&2
      return 1
    }
  elif grep -q "^${AGE_SECRET_KEY_PREFIX}" "$source"; then
    (umask 077 && cp "$source" "$identity")
  else
    echo "LỖI: '$source' không phải file khoá sao lưu." >&2
    return 1
  fi
  printf '%s' "$identity"
}

crypto_identity_recipient() {
  age-keygen -y "$1"
}
