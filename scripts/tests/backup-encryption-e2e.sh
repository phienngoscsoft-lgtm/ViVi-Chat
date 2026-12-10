#!/usr/bin/env bash
# Kiểm thử đầu-cuối sao lưu mã hoá (feature 048) — chạy trên máy dev có Docker + age.
#
#   ./scripts/tests/backup-encryption-e2e.sh
#
# Dựng Postgres + MinIO tạm trên một mạng Docker riêng, gieo CHUỖI ĐÁNH DẤU vào một tin nhắn,
# một tệp và .env, rồi kiểm từng yêu cầu của spec 048 (specs/048-at-rest-protection/quickstart.md §B).
# Khoá thử sinh lúc chạy, nằm trong thư mục tạm, bị xoá khi xong — không có khoá nào trong repo.
# Không đụng tới container/dữ liệu nào khác trên máy.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
SCRIPTS="$REPO_DIR/scripts"
RUN_ID="e2e048-$$"
NETWORK="$RUN_ID-net"
PG="$RUN_ID-pg"
MINIO="$RUN_ID-minio"
MARKER="MARKER-048-$RANDOM$RANDOM"
KMS_KEY="vivichat-key:$(openssl rand -base64 32)"
WORK="$(mktemp -d)"
DEPLOY="$WORK/deploy"
KEYS="$WORK/keys"
BACKUPS="$DEPLOY/backups"
PASSED=0
FAILED=0

cleanup() {
  docker rm -f "$PG" "$MINIO" >/dev/null 2>&1 || true
  docker network rm "$NETWORK" >/dev/null 2>&1 || true
  rm -rf -- "${WORK:?}"
}
trap cleanup EXIT

pass() { PASSED=$((PASSED + 1)); echo "  ✓ $*"; }
fail() { FAILED=$((FAILED + 1)); echo "  ✗ $*"; }
check() { local description="$1"; shift; if "$@"; then pass "$description"; else fail "$description"; fi; }
section() { echo; echo "── $* ──"; }

for tool in docker age age-keygen rsync; do
  command -v "$tool" >/dev/null 2>&1 || { echo "Thiếu '$tool' — bỏ qua e2e."; exit 0; }
done

mc_exec() {
  docker run --rm -i --network "$NETWORK" -e MC_USER=admin -e MC_PASS=adminpass-048 \
    --entrypoint bash minio/mc -c 'mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null && '"$1"
}

# Tệp nhỏ được MinIO lưu nội tuyến trong siêu dữ liệu, không quét được bằng grep trên đĩa. Tệp
# ~2MB nằm thành file dữ liệu riêng — đúng chỗ cần chứng minh là đã mã hoá.
put_large_object() {
  { echo "$2 $MARKER"; head -c 2000000 /dev/zero | tr '\0' 'x'; } \
    | docker run --rm -i --network "$NETWORK" -e MC_USER=admin -e MC_PASS=adminpass-048 \
        --entrypoint bash minio/mc -c 'mc alias set local http://minio:9000 "$MC_USER" "$MC_PASS" >/dev/null && mc pipe "$0" >/dev/null' "local/$1"
}

psql_exec() {
  docker exec -i "$PG" psql -tA -U chat -d chat -c "$1"
}

set_recipient() {
  grep -v '^BACKUP_AGE_RECIPIENT=' "$DEPLOY/.env" > "$WORK/env.tmp" || true
  [ -n "$1" ] && echo "BACKUP_AGE_RECIPIENT=$1" >> "$WORK/env.tmp"
  cat "$WORK/env.tmp" > "$DEPLOY/.env"
}

run_backup() {
  (cd "$DEPLOY" && "$SCRIPTS/backup-prod.sh" ./backups) > "$WORK/backup.log" 2>&1
}

run_restore() {
  (cd "$DEPLOY" && "$SCRIPTS/restore-prod.sh" "$@") > "$WORK/restore.log" 2>&1
}

latest_ts() {
  find "$1" -maxdepth 1 -name 'manifest_*.txt' | sed -e 's|.*/manifest_||' -e 's|\.txt$||' | sort | tail -n1
}

no_marker_in_backups() { ! grep -rq "$MARKER" "$BACKUPS"; }
no_age_files_rewritten() { grep -q "chat-attachments: 0 object mới/đổi" "$WORK/backup.log"; }
log_contains() { grep -q "$1" "$2"; }

# ---------------------------------------------------------------- Dựng môi trường

section "Dựng Postgres + MinIO tạm"
mkdir -p "$DEPLOY" "$KEYS"
docker network create "$NETWORK" >/dev/null
docker run -d --name "$PG" --network "$NETWORK" -e POSTGRES_USER=chat -e POSTGRES_PASSWORD=pgpass-048 \
  -e POSTGRES_DB=chat postgres:15-alpine >/dev/null
docker run -d --name "$MINIO" --network "$NETWORK" --network-alias minio \
  -e MINIO_ROOT_USER=admin -e MINIO_ROOT_PASSWORD=adminpass-048 -e MINIO_KMS_SECRET_KEY="$KMS_KEY" \
  minio/minio server /data >/dev/null
for _ in $(seq 1 30); do
  docker exec "$PG" pg_isready -U chat >/dev/null 2>&1 && break
  sleep 1
done
sleep 3

psql_exec "CREATE TABLE users (id text primary key, username text); CREATE TABLE messages (id serial primary key, text text);" >/dev/null
psql_exec "INSERT INTO users VALUES ('u1','alice'); INSERT INTO messages(text) VALUES ('tin bí mật $MARKER');" >/dev/null
mc_exec "mc mb local/chat-attachments >/dev/null && mc mb local/avatars >/dev/null &&
  echo 'tệp bí mật $MARKER' | mc pipe local/chat-attachments/attachments/2026/12/a1.txt >/dev/null &&
  echo 'ảnh $MARKER' | mc pipe local/avatars/user/b1/sm.webp >/dev/null"

cat > "$DEPLOY/.env" <<EOF
POSTGRES_USER=chat
POSTGRES_DB=chat
POSTGRES_PASSWORD=pgpass-048
MINIO_ROOT_USER=admin
MINIO_ROOT_PASSWORD=adminpass-048
MINIO_BUCKET=chat-attachments
APP_AVATAR_BUCKET=avatars
PG_CONTAINER=$PG
MINIO_NETWORK=$NETWORK
APP_JWT_SECRET=$MARKER-jwt-secret
MINIO_KMS_SECRET_KEY=$KMS_KEY
EOF
echo "license-$MARKER" > "$DEPLOY/license.key"

age-keygen -o "$KEYS/key-a.txt" 2>/dev/null
age-keygen -o "$KEYS/key-b.txt" 2>/dev/null
RECIPIENT_A="$(age-keygen -y "$KEYS/key-a.txt")"
RECIPIENT_B="$(age-keygen -y "$KEYS/key-b.txt")"

# ---------------------------------------------------------------- FR-005: chưa có khoá

section "Chưa cấu hình khoá → vẫn sao lưu dạng rõ, kèm cảnh báo (FR-005)"
run_backup && pass "sao lưu dạng rõ chạy được" || fail "sao lưu dạng rõ thất bại: $(tail -n5 "$WORK/backup.log")"
check "in cảnh báo bản sao lưu không mã hoá" log_contains "KHÔNG được mã hoá" "$WORK/backup.log"
check ".last-backup ghi encrypted=0" log_contains "encrypted=0" "$BACKUPS/.last-backup"
mkdir -p "$WORK/plain-set"
cp -R "$BACKUPS"/pg_*.sql.gz "$BACKUPS"/config_*.tar.gz "$BACKUPS"/minio_2* "$WORK/plain-set/"
PLAIN_TS="$(basename "$BACKUPS"/pg_*.sql.gz .sql.gz)"; PLAIN_TS="${PLAIN_TS#pg_}"
sleep 1

# ---------------------------------------------------------------- US1

section "US1 — sao lưu mã hoá (SC-001, FR-001, FR-007)"
set_recipient "$RECIPIENT_A"
run_backup && pass "sao lưu mã hoá chạy được" || fail "sao lưu mã hoá thất bại: $(tail -n8 "$WORK/backup.log")"
TS_A="$(latest_ts "$BACKUPS")"
check "có đủ pg/config/manifest/minioenc của bản $TS_A" test -f "$BACKUPS/pg_${TS_A}.sql.gz.age" \
  -a -f "$BACKUPS/config_${TS_A}.tar.gz.age" -a -f "$BACKUPS/manifest_${TS_A}.txt" -a -d "$BACKUPS/minioenc_${TS_A}"
# Bản dạng rõ của bước trước vẫn còn, nên chỉ quét thành phần của bản mã hoá.
check "không thấy chuỗi đánh dấu trong mọi thành phần mã hoá" bash -c \
  "! grep -rq '$MARKER' '$BACKUPS'/pg_${TS_A}.sql.gz.age '$BACKUPS'/config_${TS_A}.tar.gz.age '$BACKUPS'/minioenc_${TS_A} '$BACKUPS'/minioenc_live '$BACKUPS'/manifest_${TS_A}.txt"
check "nhắc còn bản dạng rõ cũ" log_contains "purge-plaintext" "$WORK/backup.log"
check ".last-backup ghi status=ok encrypted=1" log_contains "status=ok encrypted=1" "$BACKUPS/.last-backup"
sleep 1
run_backup
TS_A2="$(latest_ts "$BACKUPS")"
check "lần hai: kho tệp không đổi → không mã hoá lại object nào" no_age_files_rewritten
check "lần hai: snapshot dùng hard-link với snapshot trước" bash -c \
  "[ \"\$(ls -i '$BACKUPS/minioenc_${TS_A}/chat-attachments/attachments/2026/12/a1.txt.age' | cut -d' ' -f1)\" = \"\$(ls -i '$BACKUPS/minioenc_${TS_A2}/chat-attachments/attachments/2026/12/a1.txt.age' | cut -d' ' -f1)\" ]"

# ---------------------------------------------------------------- US2

section "US2 — khôi phục và diễn tập (SC-004, FR-009..012)"
run_restore --verify && pass "--verify không cần khoá: toàn vẹn" || fail "--verify thất bại: $(tail -n5 "$WORK/restore.log")"
run_restore && pass "diễn tập không có khoá → chỉ kiểm toàn vẹn, thoát 0" || fail "diễn tập không khoá thất bại"
check "báo cần --key để diễn tập đầy đủ" log_contains "\-\-key" "$WORK/restore.log"

if run_restore --key "$KEYS/key-a.txt"; then
  pass "diễn tập đầy đủ với khoá đúng"
else
  fail "diễn tập đầy đủ thất bại: $(tail -n10 "$WORK/restore.log")"
fi
check "diễn tập ghi .last-full-drill" test -f "$BACKUPS/.last-full-drill"

set +e
run_restore --key "$KEYS/key-b.txt"; wrong_key_exit=$?
set -e
check "khoá sai → mã thoát 2, không đụng dữ liệu" test "$wrong_key_exit" -eq 2

cp -R "$BACKUPS" "$WORK/tampered"
printf 'X' | dd of="$WORK/tampered/pg_${TS_A2}.sql.gz.age" bs=1 seek=200 conv=notrunc 2>/dev/null
set +e
(cd "$DEPLOY" && "$SCRIPTS/restore-prod.sh" "$WORK/tampered" --verify) > "$WORK/restore.log" 2>&1; tampered_exit=$?
set -e
check "bản bị sửa 1 byte → --verify mã thoát 3" test "$tampered_exit" -eq 3

section "US2 — khôi phục thật (--apply) đưa dữ liệu về đúng thời điểm sao lưu"
psql_exec "DELETE FROM messages;" >/dev/null
mc_exec "echo 'phát sinh sau sao lưu' | mc pipe local/chat-attachments/attachments/2026/12/after.txt >/dev/null &&
  mc rm local/chat-attachments/attachments/2026/12/a1.txt >/dev/null"
if (cd "$DEPLOY" && echo "KHOI PHUC" | "$SCRIPTS/restore-prod.sh" --apply --key "$KEYS/key-a.txt") > "$WORK/restore.log" 2>&1; then
  pass "--apply chạy xong"
else
  fail "--apply thất bại: $(tail -n10 "$WORK/restore.log")"
fi
check "tin nhắn đã xoá được khôi phục" bash -c "[ \"\$(docker exec -i '$PG' psql -tA -U chat -d chat -c 'SELECT count(*) FROM messages')\" = 1 ]"
check "tệp đã xoá được khôi phục đúng nội dung" bash -c \
  "docker run --rm --network '$NETWORK' -e MC_USER=admin -e MC_PASS=adminpass-048 --entrypoint bash minio/mc -c 'mc alias set local http://minio:9000 \"\$MC_USER\" \"\$MC_PASS\" >/dev/null && mc cat local/chat-attachments/attachments/2026/12/a1.txt' | grep -q '$MARKER'"
check "tệp phát sinh sau sao lưu bị gỡ" bash -c \
  "! docker run --rm --network '$NETWORK' -e MC_USER=admin -e MC_PASS=adminpass-048 --entrypoint bash minio/mc -c 'mc alias set local http://minio:9000 \"\$MC_USER\" \"\$MC_PASS\" >/dev/null && mc stat local/chat-attachments/attachments/2026/12/after.txt' >/dev/null 2>&1"

# ---------------------------------------------------------------- US3

section "US3 — thay khoá (FR-013)"
mkdir -p "$WORK/old-set"
for item in "pg_${TS_A2}.sql.gz.age" "config_${TS_A2}.tar.gz.age" "manifest_${TS_A2}.txt" "minioenc_${TS_A2}"; do
  cp -R "$BACKUPS/$item" "$WORK/old-set/"
done
set_recipient "$RECIPIENT_B"
sleep 1
run_backup
TS_B="$(latest_ts "$BACKUPS")"
check "bản mới ghi key-id của khoá B" bash -c \
  "head -n1 '$BACKUPS/manifest_${TS_B}.txt' | grep -q \"key-id=\$(printf %s '$RECIPIENT_B' | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-12)\""
set +e
run_restore --key "$KEYS/key-a.txt"; new_with_old_key=$?
set -e
check "bản mới KHÔNG mở được bằng khoá cũ" test "$new_with_old_key" -eq 2
if (cd "$DEPLOY" && "$SCRIPTS/restore-prod.sh" "$WORK/old-set" --key "$KEYS/key-a.txt") > "$WORK/restore.log" 2>&1; then
  pass "bản cũ vẫn diễn tập được bằng khoá cũ"
else
  fail "bản cũ không mở được bằng khoá cũ: $(tail -n6 "$WORK/restore.log")"
fi

section "Đồng bộ ra ngoài chỉ mang bản mã hoá (FR-002)"
# Gói dạng rõ giả lập từ trước khi bật mã hoá, trùng mẫu tên với gói của bản mã hoá (mang
# <TS> của bản dạng rõ thật để không bị dọn theo hạn lưu giữ trước khi đồng bộ).
cp "$BACKUPS/pg_${PLAIN_TS}.sql.gz" "$BACKUPS/full_${PLAIN_TS}.tar"
mkdir -p "$WORK/offsite"
echo "BACKUP_RSYNC_DEST=$WORK/offsite/" >> "$DEPLOY/.env"
sleep 1
run_backup && pass "sao lưu kèm đồng bộ rsync" || fail "sao lưu kèm đồng bộ thất bại: $(tail -n6 "$WORK/backup.log")"
grep -v '^BACKUP_RSYNC_DEST=' "$DEPLOY/.env" > "$WORK/env.tmp"; cat "$WORK/env.tmp" > "$DEPLOY/.env"
check "đích có bản mã hoá + manifest + snapshot kho tệp" bash -c \
  "ls '$WORK/offsite'/pg_*.sql.gz.age '$WORK/offsite'/manifest_*.txt >/dev/null && ls -d '$WORK/offsite'/minioenc_2*/chat-attachments >/dev/null"
check "đích KHÔNG có thành phần dạng rõ nào" bash -c \
  "[ -z \"\$(find '$WORK/offsite' -maxdepth 1 \( -name 'pg_*.sql.gz' -o -name 'config_*.tar.gz' -o -name 'minio_*' -o -name 'full_*' -o -name 'minioenc_live' -o -name '.last-backup' \))\" ]"
check "không thấy chuỗi đánh dấu ở đích" bash -c "! grep -rq '$MARKER' '$WORK/offsite'"

section "backup-key.sh status / purge-plaintext"
(cd "$DEPLOY" && "$SCRIPTS/backup-key.sh" status) > "$WORK/key.log" 2>&1 || true
check "status in key-id hiện tại" log_contains "key-id hiện tại" "$WORK/key.log"
check "status đếm bản dạng rõ còn lại" bash -c "grep -Eq 'Bản dạng rõ còn lại: [1-9]' '$WORK/key.log'"
(cd "$DEPLOY" && echo "khong" | "$SCRIPTS/backup-key.sh" purge-plaintext) > "$WORK/key.log" 2>&1 || true
check "xác nhận sai → không xoá gì" bash -c "ls '$BACKUPS'/pg_*.sql.gz >/dev/null 2>&1"
if (cd "$DEPLOY" && echo "XOA BAN RO" | "$SCRIPTS/backup-key.sh" purge-plaintext) > "$WORK/key.log" 2>&1; then
  pass "purge-plaintext chạy xong"
else
  fail "purge-plaintext thất bại: $(tail -n5 "$WORK/key.log")"
fi
check "không còn thành phần dạng rõ, bản mã hoá còn nguyên" bash -c \
  "[ -z \"\$(find '$BACKUPS' -maxdepth 1 \( -name 'pg_*.sql.gz' -o -name 'config_*.tar.gz' -o -name 'minio_*' -o -name 'full_${PLAIN_TS}.tar' \))\" ] && ls '$BACKUPS'/manifest_*.txt >/dev/null"

section "Tương thích ngược — bản dạng rõ cũ vẫn diễn tập được (FR-011)"
if (cd "$DEPLOY" && "$SCRIPTS/restore-prod.sh" "$WORK/plain-set") > "$WORK/restore.log" 2>&1; then
  pass "diễn tập bản dạng rõ không cần khoá"
else
  fail "diễn tập bản dạng rõ thất bại: $(tail -n8 "$WORK/restore.log")"
fi
check "có cảnh báo bản ở dạng rõ" log_contains "DẠNG RÕ" "$WORK/restore.log"

section "US4 — mã hoá kho tệp khi lưu (FR-014, FR-015)"
# Bản "nâng cấp": tệp có sẵn ở dạng rõ trên đĩa của MinIO.
# Chép thư mục dữ liệu của MinIO ra máy rồi quét bằng grep của máy (grep của busybox bỏ sót
# chuỗi trong file nhị phân).
marker_on_minio_disk() {
  rm -rf -- "${WORK:?}/minio-data"
  docker cp "$MINIO:/data" "$WORK/minio-data" >/dev/null 2>&1
  grep -rqa "$MARKER" "$WORK/minio-data"
}
no_marker_on_minio_disk() { ! marker_on_minio_disk; }
put_large_object chat-attachments/attachments/2026/12/large.bin "tệp lớn"
check "trước khi bật: chuỗi đánh dấu đọc được trên đĩa MinIO" marker_on_minio_disk
if (cd "$DEPLOY" && "$SCRIPTS/encrypt-file-store.sh") > "$WORK/enc.log" 2>&1; then
  pass "encrypt-file-store.sh chạy xong"
else
  fail "encrypt-file-store.sh thất bại: $(tail -n6 "$WORK/enc.log")"
fi
# Chép đè để lại bản cũ trong thùng rác nội bộ của MinIO; khởi động lại thì được dọn — đúng
# bước script hướng dẫn người vận hành.
docker restart "$MINIO" >/dev/null
for _ in $(seq 1 30); do mc_exec "mc ls local >/dev/null" 2>/dev/null && break; sleep 1; done
check "sau khi bật + khởi động lại MinIO: không còn chuỗi đánh dấu trên đĩa" no_marker_on_minio_disk
check ".env ghi MINIO_ENCRYPT_AT_REST=1" log_contains "^MINIO_ENCRYPT_AT_REST=1" "$DEPLOY/.env"
put_large_object chat-attachments/attachments/2026/12/new.bin "tệp mới"
check "tệp tải lên sau đó cũng được mã hoá trên đĩa" no_marker_on_minio_disk
check "tải về vẫn đúng nội dung (giải mã trong suốt)" bash -c \
  "docker run --rm --network '$NETWORK' -e MC_USER=admin -e MC_PASS=adminpass-048 --entrypoint bash minio/mc -c 'mc alias set local http://minio:9000 \"\$MC_USER\" \"\$MC_PASS\" >/dev/null && mc cat local/chat-attachments/attachments/2026/12/new.bin' 2>/dev/null | head -c 200 | grep -q '$MARKER'"
(cd "$DEPLOY" && "$SCRIPTS/encrypt-file-store.sh") > "$WORK/enc.log" 2>&1 || true
check "chạy lại: không mã hoá lại tệp nào" bash -c "grep -q '0 tệp vừa mã hoá' '$WORK/enc.log' && ! grep -q '[1-9][0-9]* tệp vừa mã hoá' '$WORK/enc.log'"
sleep 1
run_backup && pass "sao lưu mã hoá vẫn chạy với kho tệp đã mã hoá khi lưu" || fail "sao lưu thất bại: $(tail -n6 "$WORK/backup.log")"
if run_restore --key "$KEYS/key-b.txt"; then pass "diễn tập đầy đủ với kho tệp đã mã hoá khi lưu"; else fail "diễn tập thất bại: $(tail -n8 "$WORK/restore.log")"; fi

section "US6 — kiểm tra bảo vệ (FR-021)"
(cd "$DEPLOY" && "$SCRIPTS/check-protection.sh" --json) > "$WORK/protect.json" 2>&1 || true
protect_item_is() { grep -q "\"id\":\"$1\",\"ok\":$2" "$WORK/protect.json"; }
check "JSON có đủ 8 mục" bash -c "grep -q '\"total\":8' '$WORK/protect.json'"
check "khoá sao lưu: Đạt" protect_item_is backup_key true
check "bản sao lưu gần nhất (mã hoá, mới): Đạt" protect_item_is last_backup true
check "kho tệp mã hoá khi lưu: Đạt" protect_item_is file_store_encryption true
check "diễn tập đầy đủ gần đây: Đạt" protect_item_is full_drill true
check "chưa có đích ngoài máy chủ: Chưa đạt" protect_item_is offsite false
check "mật khẩu ngắn/mẫu: Chưa đạt" protect_item_is default_secrets false
check "không in giá trị bí mật nào (FR-008)" bash -c "! grep -q '$MARKER' '$WORK/protect.json'"
cp "$KEYS/key-a.txt" "$DEPLOY/quen-xoa.txt"
(cd "$DEPLOY" && "$SCRIPTS/check-protection.sh" --json) > "$WORK/protect.json" 2>&1 || true
check "khoá giải mã dạng rõ để quên trên máy chủ: Chưa đạt" protect_item_is backup_key false
rm -f -- "$DEPLOY/quen-xoa.txt"
(cd "$DEPLOY" && "$SCRIPTS/check-protection.sh") > "$WORK/protect.txt" 2>&1 && protect_exit=0 || protect_exit=$?
check "có mục Chưa đạt → mã thoát 1, có dòng hướng dẫn" bash -c "[ $protect_exit -eq 1 ] && grep -q '→' '$WORK/protect.txt'"

# ---------------------------------------------------------------- Edge cases

section "Biên — khoá sai định dạng phát hiện trước khi ghi gì"
set_recipient "age1khongphaikhoa"
files_before="$(find "$BACKUPS" -maxdepth 1 | wc -l)"
set +e
run_backup; bad_key_exit=$?
set -e
check "recipient sai định dạng → thất bại" test "$bad_key_exit" -ne 0
check "không có thành phần mới nào được ghi" test "$(find "$BACKUPS" -maxdepth 1 | wc -l)" -eq "$files_before"
check ".last-backup ghi status=failed" log_contains "status=failed" "$BACKUPS/.last-backup"

echo
echo "Kết quả: $PASSED đạt, $FAILED trượt"
[ "$FAILED" -eq 0 ]
