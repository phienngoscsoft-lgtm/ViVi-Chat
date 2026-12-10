#!/usr/bin/env bash

set -e

# Đóng gói bản on-premise thành MỘT file .run tự cài, mang lên máy chủ khách và chạy.
#
#   ./scripts/package-on-premise.sh --domain chat.congtyabc.vn --customer CongTyABC --days 30
#
# Kết quả: dist/app-chat-<customer>-<ngày>.run  (self-extracting: giải nén + chạy install.sh)

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPLOY_DIR="${PROJECT_ROOT}/deploy_package"
IMAGES_DIR="${DEPLOY_DIR}/images"
DIST_DIR="${PROJECT_ROOT}/dist"

DOMAIN=""
CUSTOMER=""
LICENSE_DAYS="30"
MAX_USERS="200"
TARGET_RAM_GB=""
TARGET_CPU=""

# shellcheck source=resource-profile.sh
source "$(dirname "${BASH_SOURCE[0]}")/resource-profile.sh"

usage() {
    cat <<USAGE
Cách dùng: $(basename "$0") --domain <domain-khach> [tuỳ chọn]

  --domain <domain>     Domain khách sẽ truy cập, vd chat.congtyabc.vn  (BẮT BUỘC)
  --customer <tên>      Tên khách hàng — dùng để sinh license và đặt tên file .run
  --days <N>            Số ngày hiệu lực của license (mặc định 30)
  --max-users <N>       Hạn mức tài khoản (mặc định 200)
  --target-ram <GB>     Chốt ngân sách RAM theo máy đích, vd 16
  --target-cpu <nhân>   Chốt ngân sách CPU theo máy đích, vd 8
  -h, --help            Hiện trợ giúp này

Domain được ghi vào: frontend build, nginx.conf, docker-compose.yml,
centrifugo-config/config.json và .env.example của bộ cài.

Không truyền --target-ram/--target-cpu thì install.sh tự dò cấu hình máy khách lúc
cài. Chỉ chốt sẵn khi đã biết chắc máy đích — bộ cài chốt cứng sẽ KHÔNG tự dò nữa.
USAGE
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --domain)     DOMAIN="$2"; shift 2 ;;
        --customer)   CUSTOMER="$2"; shift 2 ;;
        --days)       LICENSE_DAYS="$2"; shift 2 ;;
        --max-users)  MAX_USERS="$2"; shift 2 ;;
        --target-ram) TARGET_RAM_GB="$2"; shift 2 ;;
        --target-cpu) TARGET_CPU="$2"; shift 2 ;;
        -h|--help)    usage; exit 0 ;;
        *) echo -e "${RED}Tham số không hợp lệ: $1${NC}"; usage; exit 1 ;;
    esac
done

# Hai tham số này chỉ có nghĩa khi đi cùng nhau: chốt RAM mà để CPU tự dò (hoặc ngược
# lại) tạo ra một bộ cài nửa cố định nửa tự động, rất khó giải thích khi đọc .env.
if [ -n "${TARGET_RAM_GB}${TARGET_CPU}" ] && { [ -z "${TARGET_RAM_GB}" ] || [ -z "${TARGET_CPU}" ]; }; then
    echo -e "${RED}--target-ram và --target-cpu phải đi cùng nhau.${NC}"
    exit 1
fi

if [ -z "${DOMAIN}" ]; then
    echo -e "${RED}Thiếu --domain. Không có domain thì bản web sẽ trỏ về localhost và bộ cài vô dụng.${NC}"
    usage
    exit 1
fi

PACKAGE_NAME="app-chat-$(echo "${CUSTOMER:-onprem}" | tr -cd '[:alnum:]._-')-$(date +%Y%m%d)"
RUN_FILE="${DIST_DIR}/${PACKAGE_NAME}.run"

echo -e "${BLUE}======================================================================${NC}"
echo -e "${BLUE}  ĐÓNG GÓI APP-CHAT ON-PREMISE — domain: ${DOMAIN}${NC}"
echo -e "${BLUE}======================================================================${NC}"

rm -rf "${DEPLOY_DIR}"
mkdir -p "${IMAGES_DIR}" "${DIST_DIR}"

echo -e "${GREEN}==> 1. Biên dịch Flutter Web (Release + Obfuscated) theo domain khách...${NC}"
cd "${PROJECT_ROOT}/chat_frontend"
flutter build web --release \
    --dart-define=API_BASE_URL="https://${DOMAIN}" \
    --dart-define=CENTRIFUGO_WS_URL="wss://${DOMAIN}/connection/websocket"

echo -e "${GREEN}==> 2. Cập nhật thư mục frontend-dist...${NC}"
rm -rf "${PROJECT_ROOT}/frontend-dist"/*
mkdir -p "${PROJECT_ROOT}/frontend-dist"
cp -r build/web/* "${PROJECT_ROOT}/frontend-dist/"

echo -e "${GREEN}==> 3. Biên dịch Backend Spring Boot (JAR)...${NC}"
cd "${PROJECT_ROOT}/chat-backend"
mvn clean package -DskipTests

echo -e "${GREEN}==> 4. Build Docker Image cho Backend + sticker-seed...${NC}"
cd "${PROJECT_ROOT}"
docker build --platform linux/amd64 -t app-chat-backend:latest ./chat-backend
# Tên image phải khớp `image:` trong docker-compose.prod.yml, nếu không compose sẽ
# cố build từ ./scripts — thư mục không có trong bộ cài.
docker build --platform linux/amd64 -t app-chat-sticker-seed:latest -f ./scripts/seed-stickers.Dockerfile ./scripts

echo -e "${GREEN}==> 5. Export Docker Images ra các file .tar Offline...${NC}"
echo " - Exporting backend..."
docker save -o "${IMAGES_DIR}/backend.tar" app-chat-backend:latest

echo " - Exporting sticker-seed..."
docker save -o "${IMAGES_DIR}/sticker-seed.tar" app-chat-sticker-seed:latest

# Mọi image bên thứ ba compose cần đều phải có mặt: máy chủ khách không có Internet
# thì `docker compose up` sẽ treo ở image đầu tiên bị thiếu.
#
# Tham số thứ 3 (tuỳ chọn) là nơi kéo image khi nó không còn ở Docker Hub. Image vẫn
# được gắn lại đúng tên compose dùng, để bộ cài và các máy đã cài không phải đổi gì.
export_third_party_image() {
    local image="$1" file="$2" pull_from="${3:-$1}"
    echo " - Exporting ${image}..."
    if docker pull --platform linux/amd64 "${pull_from}"; then
        if [ "${pull_from}" != "${image}" ]; then
            docker tag "${pull_from}" "${image}"
        fi
    elif docker image inspect "${image}" >/dev/null 2>&1; then
        # MinIO đã khoá image ở cả Docker Hub lẫn quay.io (401) — không kéo mới được thì
        # đóng gói bản đã có trên máy build, cũng là bản các máy khách đang chạy.
        echo -e "${YELLOW}   Không kéo được ${pull_from} — dùng bản đã có trên máy build.${NC}"
    else
        echo -e "${RED}   Không kéo được ${pull_from} và máy build cũng chưa có ${image}.${NC}"
        exit 1
    fi
    # Bắt buộc --platform: với containerd image store, `docker save` mặc định xuất cả
    # manifest list; các platform không tải về sẽ thiếu blob → "content digest not found".
    docker save --platform linux/amd64 -o "${IMAGES_DIR}/${file}" "${image}"
}

export_third_party_image nginx:alpine                 nginx.tar
export_third_party_image postgres:15-alpine           postgres.tar
export_third_party_image redis:7-alpine               redis.tar
# MinIO đã gỡ image khỏi Docker Hub ("pull access denied") — chỉ còn trên quay.io.
export_third_party_image minio/minio:latest           minio.tar  quay.io/minio/minio:latest
export_third_party_image minio/mc:latest              mc.tar     quay.io/minio/mc:latest
export_third_party_image centrifugo/centrifugo:v6     centrifugo.tar
export_third_party_image livekit/livekit-server:v1.9  livekit.tar

echo -e "${GREEN}==> 6. Sao chép cấu hình triển khai...${NC}"
cp docker-compose.prod.yml "${DEPLOY_DIR}/docker-compose.yml"
cp nginx.conf "${DEPLOY_DIR}/nginx.conf"
cp .env.prod.example "${DEPLOY_DIR}/.env.example"
cp -r centrifugo-config "${DEPLOY_DIR}/"
cp -r livekit "${DEPLOY_DIR}/"
cp -r frontend-dist "${DEPLOY_DIR}/"

# sticker-seed mount ./scripts/seed-stickers.sh và ./scripts/sticker-assets, nên phải
# giữ đúng cấu trúc thư mục scripts/ trong bộ cài. Chỉ chép đúng 2 thứ đó —
# KHÔNG chép cả thư mục scripts/ vì trong đó có license_private.key.
mkdir -p "${DEPLOY_DIR}/scripts"
cp scripts/seed-stickers.sh "${DEPLOY_DIR}/scripts/"
cp -r scripts/sticker-assets "${DEPLOY_DIR}/scripts/sticker-assets"
# install.sh source file này để tính ngân sách RAM/CPU theo máy khách.
cp scripts/resource-profile.sh "${DEPLOY_DIR}/scripts/"
# Đưa thêm script backup vào để cài đặt cronjob trên VPS khách
cp scripts/backup-prod.sh "${DEPLOY_DIR}/scripts/"
# backup-prod.sh gọi script này trước khi ghi; nó cũng là cron cảnh báo đĩa độc lập.
cp scripts/check-disk-space.sh "${DEPLOY_DIR}/scripts/"
# Hai script cảnh báo còn lại mà setup-backup.sh đặt cron. Thiếu file nào ở đây là cron
# của file đó lỗi "không tìm thấy" mỗi lần chạy mà không ai hay — pg-health.sh từng bị
# sót đúng kiểu này.
cp scripts/pg-health.sh "${DEPLOY_DIR}/scripts/"
cp scripts/check-uptime.sh "${DEPLOY_DIR}/scripts/"
# Bản tóm tắt một màn hình cho người vận hành; cron gửi nó vào webhook mỗi sáng.
cp scripts/health-summary.sh "${DEPLOY_DIR}/scripts/"
# Bốn script trên đều gửi cảnh báo qua file này — thiếu nó là mọi cảnh báo câm.
cp scripts/send-alert.sh "${DEPLOY_DIR}/scripts/"
# Backup chưa khôi phục thử là backup chưa được chứng minh — script diễn tập phải đi
# kèm bộ cài, không thì khách sẽ không bao giờ thử.
cp scripts/restore-prod.sh "${DEPLOY_DIR}/scripts/"
# Một lệnh cài đặt cho toàn bộ việc sao lưu — người cài không phải nhớ chuỗi thao tác.
cp scripts/setup-backup.sh "${DEPLOY_DIR}/scripts/"
# Bảo vệ dữ liệu lưu trữ (048): khoá sao lưu, mã hoá kho tệp, kiểm tra bảo vệ. backup-prod.sh
# và restore-prod.sh `source` hai file trong lib/ — thiếu chúng là cả sao lưu lẫn khôi phục chết.
cp scripts/backup-key.sh scripts/encrypt-file-store.sh scripts/check-protection.sh "${DEPLOY_DIR}/scripts/"
mkdir -p "${DEPLOY_DIR}/scripts/lib"
cp scripts/lib/backup-crypto.sh scripts/lib/mc-helper.sh "${DEPLOY_DIR}/scripts/lib/"
chmod +x "${DEPLOY_DIR}/scripts/backup-prod.sh" "${DEPLOY_DIR}/scripts/check-disk-space.sh" \
         "${DEPLOY_DIR}/scripts/pg-health.sh" "${DEPLOY_DIR}/scripts/check-uptime.sh" \
         "${DEPLOY_DIR}/scripts/health-summary.sh" "${DEPLOY_DIR}/scripts/send-alert.sh" \
         "${DEPLOY_DIR}/scripts/restore-prod.sh" "${DEPLOY_DIR}/scripts/setup-backup.sh" \
         "${DEPLOY_DIR}/scripts/backup-key.sh" "${DEPLOY_DIR}/scripts/encrypt-file-store.sh" \
         "${DEPLOY_DIR}/scripts/check-protection.sh"

echo -e "${GREEN}==> 6b. Thay domain mặc định bằng domain khách...${NC}"
# Domain nằm rải rác ở 4 file; sót một chỗ là hỏng một tính năng khác nhau:
#   nginx.conf   → server_name + đường dẫn chứng chỉ SSL
#   compose      → APP_STORAGE_PUBLIC_BASE_URL (presigned URL ký theo Host → sai là 403)
#                  và bản sao của nó ở sticker-seed (URL ghi cứng vào DB lúc seed)
#   centrifugo   → allowed_origins (sai là WebSocket bị từ chối)
#   .env.example → giá trị mặc định người cài nhìn thấy
DEFAULT_DOMAIN="chat.sync.greentomatoes.online"
replace_domain_in() {
    local file="$1"
    sed -i.bak -e "s|${DEFAULT_DOMAIN}|${DOMAIN}|g" -e "s|chat\.yourdomain\.com|${DOMAIN}|g" "${file}"
    rm -f "${file}.bak"
}
replace_domain_in "${DEPLOY_DIR}/nginx.conf"
replace_domain_in "${DEPLOY_DIR}/docker-compose.yml"
replace_domain_in "${DEPLOY_DIR}/centrifugo-config/config.json"
replace_domain_in "${DEPLOY_DIR}/.env.example"

# Chốt an toàn: không được sót placeholder nào chưa thay. `chat.yourdomain.com` luôn là
# placeholder. `${DEFAULT_DOMAIN}` thì tuỳ: khi đóng gói cho CHÍNH domain đó (triển khai
# trên hạ tầng của mình), chuỗi còn lại trong file là kết quả đúng chứ không phải sót —
# kiểm tra nó lúc ấy khiến script tự chặn mình.
leftover_patterns=("chat\.yourdomain\.com")
if [ "${DOMAIN}" != "${DEFAULT_DOMAIN}" ]; then
    leftover_patterns+=("${DEFAULT_DOMAIN}")
else
    echo -e "${YELLOW} - Domain đích trùng domain mặc định — bỏ qua bước kiểm tra chuỗi đó.${NC}"
fi

for pattern in "${leftover_patterns[@]}"; do
    if grep -qr "${pattern}" "${DEPLOY_DIR}" --exclude-dir=images --exclude-dir=frontend-dist 2>/dev/null; then
        echo -e "${RED}DỪNG: vẫn còn domain chưa thay trong bộ cài (${pattern}).${NC}"
        grep -rn "${pattern}" "${DEPLOY_DIR}" --exclude-dir=images --exclude-dir=frontend-dist || true
        exit 1
    fi
done

echo -e "${GREEN}==> 6c. Ngân sách RAM/CPU cho máy chủ đích...${NC}"
if [ -n "${TARGET_RAM_GB}" ]; then
    echo " - Chốt sẵn theo máy đích: ${TARGET_RAM_GB}GB RAM, ${TARGET_CPU} nhân CPU"
    # Gỡ khối mặc định trước khi ghi khối chốt: hai dòng cùng key trong .env thì compose
    # lấy dòng sau, nhưng người đọc file lại tưởng dòng đầu mới là giá trị đang chạy.
    sed -i.bak -E '/^(MEM_[A-Z_]+|CPU_[A-Z_]+|RESOURCE_PROFILE|REDIS_MAXMEMORY|REDIS_PUBSUB_[A-Z]+|PG_SHARED_BUFFERS|PG_EFFECTIVE_CACHE_SIZE|PG_WORK_MEM|PG_MAINTENANCE_WORK_MEM|PG_MAX_CONNECTIONS|PG_AUTOVACUUM_[A-Z_]+|PG_GIN_PENDING_LIST_LIMIT|JVM_MAX_RAM_PERCENT|JVM_EXTRA_OPTS|APP_DB_POOL_MAX|APP_DB_POOL_MIN_IDLE|APP_PUSH_DISPATCH_CORE_SIZE|APP_PUSH_DISPATCH_MAX_SIZE|APP_STORAGE_MAX_[A-Z]+_MB|APP_MULTIPART_MAX_[A-Z_]+)=/d' "${DEPLOY_DIR}/.env.example"
    rm -f "${DEPLOY_DIR}/.env.example.bak"
    {
        echo ""
        echo "# ===== Ngân sách tài nguyên — CHỐT SẴN lúc đóng gói ====="
        echo "# Đóng gói cho máy ${TARGET_RAM_GB}GB RAM / ${TARGET_CPU} nhân CPU."
        echo "# RESOURCE_PROFILE_LOCKED=1 nên install.sh giữ nguyên khối này, KHÔNG tự dò."
        echo "# Máy thật khác cấu hình thì xoá dòng LOCKED rồi chạy lại ./install.sh."
        echo "RESOURCE_PROFILE_LOCKED=1"
        print_resource_budget "$((TARGET_RAM_GB * 1024))" "${TARGET_CPU}"
    } >> "${DEPLOY_DIR}/.env.example"
else
    echo " - Không chốt sẵn — install.sh sẽ tự dò RAM/CPU của máy khách lúc cài."
fi

# Compose mount file này read-only; thiếu file thì Docker tạo một THƯ MỤC trùng tên.
# Backend vẫn sống (rơi về Mock Mode) nhưng push notification im lặng không lý do.
if [ -f "firebase-service-account.json" ]; then
    cp firebase-service-account.json "${DEPLOY_DIR}/"
    echo -e "${GREEN} - Đã đính kèm firebase-service-account.json (push notification bật).${NC}"
else
    echo '{}' > "${DEPLOY_DIR}/firebase-service-account.json"
    echo -e "${YELLOW} - Không có firebase-service-account.json → tạo file rỗng, push chạy Mock Mode.${NC}"
fi

# Tab GIF: key KLIPY nằm trong .env của máy build (KHÔNG phải .env.prod.example — file
# đó nằm trong git, chép key thật vào là commit secret). Bộ cài thì được: deploy_package/
# và dist/ đều bị .gitignore bỏ qua.
# Không có key → backend trả /api/gifs/config {"enabled": false} và client ẩn hẳn tab GIF.
KLIPY_KEY="${KLIPY_API_KEY:-}"
if [ -z "${KLIPY_KEY}" ] && [ -f ".env" ]; then
    KLIPY_KEY="$(grep -E '^KLIPY_API_KEY=' .env | tail -n1 | cut -d= -f2- | tr -d '"'"'"' \r')"
fi
if [ -n "${KLIPY_KEY}" ]; then
    # `&` trong vế thay thế của sed nghĩa là "cả chuỗi vừa khớp" — không escape thì key
    # chứa `&` sẽ bị ghi sai mà không có lỗi nào báo ra.
    sed -i.bak -E "s|^KLIPY_API_KEY=.*|KLIPY_API_KEY=${KLIPY_KEY//&/\\&}|" "${DEPLOY_DIR}/.env.example"
    rm -f "${DEPLOY_DIR}/.env.example.bak"
    echo -e "${GREEN} - Đã nhúng KLIPY_API_KEY từ .env máy build (tab GIF bật sẵn).${NC}"
else
    echo -e "${YELLOW} - Không tìm thấy KLIPY_API_KEY → tab GIF sẽ TẮT. Điền vào .env trên VPS để bật.${NC}"
fi

echo -e "${GREEN}==> 6d. License...${NC}"
if [ ! -f "license.key" ] && [ -n "${CUSTOMER}" ]; then
    echo " - Chưa có license.key, tự sinh cho ${CUSTOMER} (${LICENSE_DAYS} ngày)..."
    python3 scripts/generate_license.py --customer "${CUSTOMER}" --days "${LICENSE_DAYS}" --max-users "${MAX_USERS}"
fi

if [ -f "license.key" ]; then
    cp license.key "${DEPLOY_DIR}/license.key"
    echo -e "${GREEN} - Đã đính kèm license.key vào bộ cài.${NC}"
else
    echo -e "${RED} - CHƯA CÓ license.key. Sinh license trước khi giao khách:${NC}"
    echo -e "${RED}   python3 scripts/generate_license.py --customer TenKhachHang --days 30${NC}"
fi

# Chốt an toàn: private key ký license KHÔNG bao giờ được nằm trong bộ cài.
if find "${DEPLOY_DIR}" -name 'license_private.key' -print -quit | grep -q .; then
    echo -e "${RED}DỪNG: phát hiện license_private.key trong bộ cài — huỷ đóng gói.${NC}"
    exit 1
fi

echo -e "${GREEN}==> 7. Tạo Script Cài đặt 1-Click (install.sh)...${NC}"
# Dòng DOMAIN được ghi trước, phần thân dùng heredoc quoted để shell KHÔNG nội suy
# các biến chỉ tồn tại lúc chạy trên máy khách.
{
    echo "#!/usr/bin/env bash"
    echo "DOMAIN=\"${DOMAIN}\""
} > "${DEPLOY_DIR}/install.sh"

cat << 'EOF' >> "${DEPLOY_DIR}/install.sh"

set -e

echo "================================================================="
echo "        HỆ THỐNG APP-CHAT ON-PREMISE - SCRIPT CÀI ĐẶT 1-CLICK     "
echo "================================================================="

cd "$(dirname "$0")"

set_env_var() {
    local key="$1" value="$2"
    if grep -q "^${key}=" .env; then
        sed -i.bak "s|^${key}=.*|${key}=${value}|" .env
    else
        echo "${key}=${value}" >> .env
    fi
    rm -f .env.bak
}

# Nâng cấp bản cài cũ: .env được giữ nguyên để không mất secret đang dùng, nhưng biến
# của những tính năng thêm về sau (vd KLIPY_API_KEY của tab GIF) sẽ vắng mặt vĩnh viễn.
# Backend đọc ra rỗng rồi tự tắt tính năng, không có gì báo cho người cài biết — tính
# năng "không tồn tại" trong mắt người dùng cuối. Bổ sung đúng những key còn thiếu.
#
# Nhóm ngân sách RAM/CPU KHÔNG merge: giá trị trong .env.example tính cho máy 16GB,
# chép sang máy 2GB là dựng hàng rào cao hơn RAM thật. apply_resource_profile lo phần đó.
merge_new_env_keys() {
    # REDIS_ để trần sẽ nuốt cả REDIS_PASSWORD — phải liệt kê đúng biến ngân sách.
    local budget_prefixes='^(MEM_|CPU_|RESOURCE_PROFILE|REDIS_MAXMEMORY|REDIS_PUBSUB_|PG_|JVM_|APP_DB_POOL_|APP_PUSH_DISPATCH_|APP_STORAGE_MAX_|APP_MULTIPART_MAX_)'
    local added=()
    local skipped_secrets=()
    local line key value

    # .env không kết thúc bằng newline thì dòng đầu tiên append vào sẽ dính đuôi dòng cũ.
    if [ -n "$(tail -c1 .env)" ]; then
        echo "" >> .env
    fi

    while IFS= read -r line; do
        key="${line%%=*}"
        value="${line#*=}"
        if [[ "${key}" =~ ${budget_prefixes} ]]; then
            continue
        fi
        if grep -q "^${key}=" .env; then
            continue
        fi
        # Placeholder secret KHÔNG được chép sang: .env trông như đã cấu hình đầy đủ
        # trong khi giá trị là chuỗi ai cũng đoán được. Thà để trống rồi báo người cài.
        if [[ "${value}" == *thay_the_bang* || "${value}" == CHANGE_ME* ]]; then
            skipped_secrets+=("${key}")
            continue
        fi
        echo "${line}" >> .env
        added+=("${key}")
    done < <(grep -E '^[A-Z][A-Z0-9_]*=' .env.example)

    if [ ${#added[@]} -gt 0 ]; then
        echo "--> Bộ cài này có ${#added[@]} biến chưa có trong .env, đã thêm giá trị mặc định:"
        printf '      %s\n' "${added[@]}"
        echo "    Biến để TRỐNG nghĩa là tính năng đó TẮT — xem ./.env rồi điền nếu cần dùng."
    fi
    if [ ${#skipped_secrets[@]} -gt 0 ]; then
        echo "    CẢNH BÁO: ${#skipped_secrets[@]} secret có trong bộ cài nhưng thiếu trong .env:"
        printf '      %s\n' "${skipped_secrets[@]}"
        echo "    KHÔNG tự điền được (placeholder là chuỗi công khai) — tự sinh bằng"
        echo "    'openssl rand -hex 32' rồi thêm vào ./.env trước khi chạy lại."
    fi
}

# Khoá mã hoá kho tệp khi lưu (048). Có khoá chưa có nghĩa là đã mã hoá gì — chỉ khi
# MINIO_ENCRYPT_AT_REST=1 thì bucket mới mã hoá mặc định — nên bản nâng cấp cũng được sinh
# sẵn để encrypt-file-store.sh dùng được ngay. KHÔNG BAO GIỜ thay khoá đã có: tệp đã mã hoá
# bằng khoá cũ sẽ không đọc được nữa.
ensure_minio_kms_key() {
    if grep -q '^MINIO_KMS_SECRET_KEY=..*' .env; then
        return
    fi
    set_env_var "MINIO_KMS_SECRET_KEY" "vivichat-key:$(openssl rand -base64 32)"
    echo "--> Đã sinh khoá mã hoá kho tệp (MINIO_KMS_SECRET_KEY trong .env)."
}

# Mặc định cũ của hạn mức kho cá nhân, và mặc định mới từ 2026-08-10.
MY_DOCUMENTS_QUOTA_MB_OLD_DEFAULT=100
MY_DOCUMENTS_QUOTA_MB_NEW_DEFAULT=5120

# Khi một biến ĐÃ CÓ trong .env đổi mặc định thì merge_new_env_keys không giúp được:
# hàm đó chỉ thêm key còn thiếu. Bản cài cũ sẽ giữ 100MB vĩnh viễn và người cài không
# hiểu vì sao bộ cài mới "không có tác dụng".
#
# Chỉ nâng đúng những .env còn để nguyên mặc định cũ — con số khác nghĩa là người vận
# hành đã cân theo đĩa máy mình, ghi đè lên đó là tự ý nới trần lưu trữ của họ.
raise_my_documents_quota_from_old_default() {
    local current
    current="$(grep -E '^APP_MY_DOCUMENTS_QUOTA_MB=' .env | tail -n1 | cut -d= -f2- | tr -d ' \r')"
    [ "${current}" = "${MY_DOCUMENTS_QUOTA_MB_OLD_DEFAULT}" ] || return 0

    set_env_var APP_MY_DOCUMENTS_QUOTA_MB "${MY_DOCUMENTS_QUOTA_MB_NEW_DEFAULT}"
    echo "--> Hạn mức kho cá nhân: ${MY_DOCUMENTS_QUOTA_MB_OLD_DEFAULT}MB → ${MY_DOCUMENTS_QUOTA_MB_NEW_DEFAULT}MB (5GB) theo mặc định mới."
    echo "    Đây là trần MỖI NGƯỜI DÙNG: nhu cầu đĩa = trần × số người dùng."
    echo "    Đĩa chật thì hạ APP_MY_DOCUMENTS_QUOTA_MB trong ./.env rồi chạy lại:"
    echo "      docker compose up -d backend"
}

# Ngân sách chốt NHỎ HƠN máy thật là hợp lệ: VPS chạy chung nhiều dịch vụ thì cố ý chỉ
# chia cho app-chat một phần. Vì hợp lệ nên script không tự nâng — nhưng đó cũng đúng là
# cách một bộ cài đóng nhầm máy đích sống sót âm thầm qua mọi lần cài lại. Hàng rào 2GB
# trên máy 15GB không sai với script, chỉ sai với thực tế. Nói to ra và chỉ đường.
warn_if_locked_budget_underuses_machine() {
    local locked_ram_gb="$1" ram_mb="$2"
    [ -n "${locked_ram_gb}" ] || return 0

    # Các bậc hồ sơ cách nhau đúng một lần gấp đôi, nên "máy to gấp đôi hồ sơ" nghĩa là
    # lệch trọn ít nhất một bậc. Cộng 1024 dung sai vì MemTotal luôn nhỏ hơn RAM vật lý
    # (kernel giữ lại một phần) — máy 16GB thật thường chỉ báo ~15.5GB.
    if [ "$((ram_mb + 1024))" -lt "$((locked_ram_gb * 2048))" ]; then
        return 0
    fi

    echo "    CẢNH BÁO: ngân sách chốt cho máy ${locked_ram_gb}GB, nhưng máy này có ${ram_mb} MB RAM."
    echo "    Phần lớn tài nguyên đang bỏ không — trần upload, cache Postgres và pool DB"
    echo "    đều đang ở mức của máy nhỏ. Cố ý giới hạn thì bỏ qua dòng này."
    echo "    Muốn dùng hết máy, cài lại với:"
    echo "      RECOMPUTE_RESOURCES=1 ./install.sh"
}

# Ghi những biến ngân sách CÒN THIẾU trong .env, giữ nguyên các giá trị đã có.
# Dùng cho bản cài cũ nâng cấp lên: người cài có thể đã cân chỉnh tay, chỉ điền vào chỗ
# trống. `profile_ram_mb` là RAM của HỒ SƠ muốn áp, không nhất thiết là RAM máy thật.
fill_missing_budget_keys() {
    local profile_ram_mb="$1" cores="$2" key value added=0

    while IFS='=' read -r key value; do
        [ -n "${key}" ] || continue
        if ! grep -q "^${key}=" .env; then
            set_env_var "${key}" "${value}"
            added=$((added + 1))
        fi
    done < <(print_resource_budget "${profile_ram_mb}" "${cores}")

    if [ "${added}" -gt 0 ]; then
        echo "    Bổ sung ${added} biến ngân sách mới của bản này."
    fi
    return 0
}

# Có biến ngân sách nào của bản này chưa có trong .env không.
#
# Trước đây chỗ gọi chỉ dò hai biến cố định (MEM_BACKEND, APP_DB_POOL_MAX). Biến ngân
# sách nào ra đời SAU hai biến đó sẽ không bao giờ được ghi vào .env của bản cài cũ —
# merge_new_env_keys cố tình bỏ qua cả nhóm — nên compose lặng lẽ dùng giá trị mặc định
# của nó, có thể là mức của máy nhỏ hơn nhiều. Dò theo đúng danh sách key mà
# print_resource_budget sinh ra thì thêm biến mới không cần sửa lại chỗ này nữa.
env_missing_any_budget_key() {
    # shellcheck source=scripts/resource-profile.sh
    source ./scripts/resource-profile.sh

    local ram_mb cores key
    ram_mb=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
    cores=$(nproc)

    while IFS='=' read -r key _; do
        [ -n "${key}" ] || continue
        grep -q "^${key}=" .env || return 0
    done < <(print_resource_budget "${ram_mb}" "${cores}")
    return 1
}

# Ngân sách RAM/CPU theo máy chủ thật. Bảng số nằm trong scripts/resource-profile.sh —
# dùng chung với lúc đóng gói để hai bên không lệch nhau.
apply_resource_profile() {
    # shellcheck source=scripts/resource-profile.sh
    source ./scripts/resource-profile.sh

    local ram_mb cores
    ram_mb=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
    cores=$(nproc)

    if grep -q "^RESOURCE_PROFILE_LOCKED=1" .env 2>/dev/null; then
        local locked_profile locked_ram_gb
        locked_profile=$(grep '^RESOURCE_PROFILE=' .env | cut -d= -f2)
        locked_ram_gb=${locked_profile%%GB*}

        # Chốt sẵn là MẶC ĐỊNH, không phải bắt buộc: người cài biết máy thật khác máy đích
        # thì yêu cầu tính lại ngay trên dòng lệnh, khỏi phải sửa .env bằng tay.
        if [ "${RECOMPUTE_RESOURCES:-0}" = "1" ]; then
            echo "--> RECOMPUTE_RESOURCES=1 — bỏ ngân sách chốt sẵn (${locked_profile}), tính lại theo máy thật."
            sed -i.bak "/^RESOURCE_PROFILE_LOCKED=/d" .env && rm -f .env.bak
        # Ngân sách chốt cho máy lớn hơn máy thật thì hàng rào rộng hơn cả RAM vật lý —
        # vô tác dụng, y như chưa từng đặt giới hạn. Thà bỏ ý định lúc đóng gói còn hơn
        # giao cho khách một bộ cài trông như có bảo vệ mà thực ra không.
        elif [ -n "${locked_ram_gb}" ] && [ "$((locked_ram_gb * 1024))" -gt "$((ram_mb + 1024))" ]; then
            echo "    CẢNH BÁO: bộ cài chốt cho máy ${locked_ram_gb}GB nhưng máy này chỉ có ${ram_mb} MB."
            echo "    Bỏ ngân sách đã chốt, tính lại theo máy thật."
            sed -i.bak "/^RESOURCE_PROFILE_LOCKED=/d" .env && rm -f .env.bak
        else
            echo "--> Ngân sách tài nguyên đã chốt sẵn lúc đóng gói (${locked_profile}) — giữ nguyên."
            warn_if_locked_budget_underuses_machine "${locked_ram_gb}" "${ram_mb}"
            # "Giữ nguyên" chỉ áp cho những biến ĐÃ có. Biến ngân sách mới của bản này
            # vẫn phải điền, nếu không compose rơi về mặc định của chính nó — mặc định
            # đó tính cho một cỡ máy khác, tức đúng cái mà bản chốt sẵn muốn tránh.
            fill_missing_budget_keys "$((locked_ram_gb * 1024))" "${cores}"
            for var in CPU_BACKEND CPU_LIVEKIT CPU_POSTGRES CPU_MINIO CPU_CENTRIFUGO CPU_REDIS CPU_NGINX; do
                local current_val
                current_val=$(grep "^${var}=" .env 2>/dev/null | cut -d= -f2 || true)
                if [ -n "${current_val}" ]; then
                    local capped_val
                    capped_val=$(awk -v val="${current_val}" -v c="${cores}" 'BEGIN { if (val > c) print c; else print val }')
                    set_env_var "${var}" "${capped_val}"
                fi
            done
            return
        fi
    fi

    while IFS='=' read -r key value; do
        [ -n "${key}" ] && set_env_var "${key}" "${value}"
    done < <(print_resource_budget "${ram_mb}" "${cores}")

    echo "--> Máy chủ: ${ram_mb} MB RAM, ${cores} nhân CPU → ngân sách $(grep '^RESOURCE_PROFILE=' .env | cut -d= -f2)"

    if [ "${ram_mb}" -lt 3000 ]; then
        echo "    CẢNH BÁO: dưới 3GB RAM — đây là mức TỐI THIỂU chạy được, không phải mức khuyến nghị."
        echo "    Đã áp hồ sơ 2GB: trần upload hạ xuống 25MB, pool DB 8, stack quan sát TẮT."
        echo "    Phù hợp dưới ~20 người dùng, gọi 1:1. Gọi video nhóm 3+ người sẽ giật."
    elif [ "${ram_mb}" -lt 7000 ]; then
        echo "    CẢNH BÁO: dưới 8GB RAM, gọi video nhóm nhiều người sẽ chật vật."
    fi
    if [ "${cores}" -lt 4 ]; then
        echo "    CẢNH BÁO: dưới 4 nhân CPU, LiveKit sẽ nghẽn khi có 2 cuộc gọi nhóm cùng lúc."
    fi
}

# Máy dưới 3GB RAM gần như chắc chắn OOM nếu không có swap. Không phải vì tổng mức
# dùng vượt RAM — ngân sách đã tính để không vượt — mà vì các ĐỢT NGẮN: JVM lúc khởi
# động, Postgres lúc VACUUM, backend lúc nhận một tệp đính kèm. Không có swap thì mỗi
# đợt như vậy là một lần OOM killer chọn ngẫu nhiên một tiến trình để giết.
#
# Đây là thay đổi cấu hình máy chủ, nên script nói rõ mình làm gì và bỏ qua được bằng
# SKIP_SWAP_SETUP=1 nếu quản trị viên tự lo (zram, swap partition sẵn có...).
ensure_swap_for_small_ram() {
    local ram_mb swap_mb
    ram_mb=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
    swap_mb=$(awk '/SwapTotal/ {print int($2/1024)}' /proc/meminfo)

    [ "${ram_mb}" -ge 3000 ] && return 0
    if [ "${swap_mb}" -ge 1500 ]; then
        echo "--> RAM ${ram_mb} MB, swap ${swap_mb} MB — đủ đệm cho các đợt xin bộ nhớ ngắn."
        return 0
    fi
    if [ "${SKIP_SWAP_SETUP:-0}" = "1" ]; then
        echo "    CẢNH BÁO: RAM ${ram_mb} MB, swap ${swap_mb} MB và SKIP_SWAP_SETUP=1."
        echo "    Hệ thống sẽ chạy nhưng dễ bị OOM-kill lúc cao điểm."
        return 0
    fi

    echo "--> RAM ${ram_mb} MB, swap ${swap_mb} MB — quá mỏng. Tạo swapfile 2GB tại /swapfile."
    if [ -f /swapfile ]; then
        echo "    Đã có /swapfile, chỉ bật lại."
    else
        fallocate -l 2G /swapfile 2>/dev/null || dd if=/dev/zero of=/swapfile bs=1M count=2048 status=none
        chmod 600 /swapfile
        mkswap /swapfile >/dev/null
    fi
    swapon /swapfile 2>/dev/null || true
    grep -q '^/swapfile' /etc/fstab 2>/dev/null || echo '/swapfile none swap sw 0 0' >> /etc/fstab

    # Swap chỉ nên là lưới an toàn, không phải chỗ chạy thường trực: swappiness mặc
    # định 60 đẩy cả trang đang nóng xuống đĩa và mọi thứ chậm như bò.
    sysctl -w vm.swappiness=10 >/dev/null 2>&1 || true
    grep -q '^vm.swappiness' /etc/sysctl.conf 2>/dev/null || echo 'vm.swappiness=10' >> /etc/sysctl.conf
    echo "    Đã bật swap 2GB (vm.swappiness=10, giữ qua reboot)."
}

# Đĩa đầy là kiểu hỏng khó chịu nhất: Postgres ngừng ghi, và người dùng chỉ thấy "gửi
# tin thất bại" không rõ lý do. Chặn ngay từ lúc cài thay vì để phát hiện sau ba tháng.
check_disk_space() {
    local avail_gb
    avail_gb=$(df -P . | awk 'NR==2 {print int($4/1024/1024)}')
    echo "--> Dung lượng trống: ${avail_gb} GB"

    if [ "${avail_gb}" -lt 25 ]; then
        echo "LỖI: cần tối thiểu 25GB trống để nạp image và khởi chạy. Dọn đĩa rồi chạy lại."
        exit 1
    fi
    if [ "${avail_gb}" -lt 100 ]; then
        echo "    CẢNH BÁO: dưới 100GB — với ~200 người dùng, kho tệp đính kèm tiêu"
        echo "    khoảng 12GB/tháng. Cân nhắc hạ APP_STORAGE_MAX_VIDEO_MB / MAX_FILE_MB"
        echo "    trong .env, và đẩy backup sang máy khác."
    fi
}


command -v docker >/dev/null 2>&1 || { echo "LỖI: chưa cài Docker."; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "LỖI: cần Docker Compose v2 (docker compose)."; exit 1; }

# Dừng ngay thay vì chỉ cảnh báo: docker-compose mount ./license.key vào container,
# thiếu file thì Docker tạo một THƯ MỤC trùng tên và backend sẽ crash-loop liên tục
# với lỗi khó hiểu. Chặn ở đây cho thông báo rõ ràng hơn nhiều.
if [ ! -f "license.key" ]; then
    echo "LỖI: Không tìm thấy file license.key trong thư mục triển khai."
    echo "Vui lòng đặt file license.key (do nhà cung cấp cấp) vào đây rồi chạy lại ./install.sh"
    exit 1
fi

check_disk_space
ensure_swap_for_small_ram

# --- .env: sinh secret ngẫu nhiên ngay lần cài đầu ------------------------------
# Placeholder trong .env.example là chuỗi "thay_the_bang_..." — nếu người cài quên
# đổi thì hệ thống chạy bằng secret ai cũng đoán được. Sinh sẵn để không ai phải nhớ.
if [ ! -f ".env" ]; then
    command -v openssl >/dev/null 2>&1 || { echo "LỖI: cần openssl để sinh secret."; exit 1; }
    echo "--> Tạo .env với secret ngẫu nhiên..."
    cp .env.example .env
    for var in APP_JWT_SECRET CENTRIFUGO_API_KEY CENTRIFUGO_HMAC_SECRET \
               POSTGRES_PASSWORD REDIS_PASSWORD MINIO_ROOT_PASSWORD \
               LIVEKIT_API_SECRET CENTRIFUGO_ADMIN_PASSWORD CENTRIFUGO_ADMIN_SECRET \
               APP_AUTH_REGISTRATION_SECRET; do
        set_env_var "${var}" "$(openssl rand -hex 32)"
    done

    # Mật khẩu admin do NGƯỜI thật gõ tay nên không dùng chuỗi hex 64 ký tự. Bỏ ký tự
    # dễ nhìn nhầm (/ + = O 0 l I) để đọc qua điện thoại không sai.
    ADMIN_PASSWORD="$(LC_ALL=C tr -dc 'A-HJ-NP-Za-km-z2-9' < /dev/urandom | head -c 14)"
    set_env_var "APP_ADMIN_PASSWORD" "${ADMIN_PASSWORD}"
    # Bản cài mới: tệp mã hoá khi lưu ngay từ tệp đầu tiên (048).
    ensure_minio_kms_key
    set_env_var "MINIO_ENCRYPT_AT_REST" "1"
    chmod 600 .env
    apply_resource_profile
    echo "--> Đã sinh secret. Xem lại ./.env nếu cần chỉnh giới hạn dung lượng."
else
    echo "--> Đã có .env sẵn, giữ nguyên (không ghi đè secret đang dùng)."
    # Bản cài cũ nâng cấp lên: thiếu bất kỳ biến ngân sách nào (RAM/CPU, pool DB, trần
    # upload, trần Redis — mỗi bản có thể thêm) thì tính lại theo máy thật, secret giữ
    # nguyên. Chạy TRƯỚC merge_new_env_keys: hàm merge cố tình bỏ qua nhóm ngân sách.
    if env_missing_any_budget_key; then
        apply_resource_profile
    fi
    merge_new_env_keys
    # Bản nâng cấp: có khoá sẵn nhưng giữ MINIO_ENCRYPT_AT_REST như cũ — tệp có sẵn phải mã hoá
    # bằng scripts/encrypt-file-store.sh (người vận hành chủ động chạy).
    ensure_minio_kms_key
    raise_my_documents_quota_from_old_default
fi

# --- SSL: nginx.conf trỏ cứng vào /etc/letsencrypt, thiếu cert là nginx chết ------
CERT_DIR="/etc/letsencrypt/live/${DOMAIN}"
if [ ! -f "${CERT_DIR}/fullchain.pem" ]; then
    echo "--> Chưa có chứng chỉ cho ${DOMAIN}. Tạo chứng chỉ TỰ KÝ để hệ thống chạy được ngay."
    mkdir -p "${CERT_DIR}"
    openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
        -keyout "${CERT_DIR}/privkey.pem" -out "${CERT_DIR}/fullchain.pem" \
        -subj "/CN=${DOMAIN}" >/dev/null 2>&1
    SELF_SIGNED=1
fi

# --- Gia hạn chứng chỉ tự động ----------------------------------------------------
# Chứng chỉ Let's Encrypt sống 90 ngày. Hết hạn là đứt TOÀN BỘ hệ thống chứ không
# riêng bản web: app mobile và desktop cũng gọi API/websocket/media qua chính nginx
# này, và client native không có nút "bỏ qua cảnh báo" như trình duyệt.
#
# certbot cài qua apt/snap đã sẵn timer chạy 2 lần/ngày, nhưng chế độ standalone cần
# cổng 80 — mà nginx đang giữ. Không có hook thì timer đó thất bại ÂM THẦM mỗi ngày,
# tới ngày thứ 90 mới lộ ra. Hai hook dưới nhường cổng cho certbot rồi trả lại.
install_certbot_nginx_hooks() {
    local install_dir="$1"
    mkdir -p /etc/letsencrypt/renewal-hooks/pre /etc/letsencrypt/renewal-hooks/post

    # Hook trong renewal-hooks/{pre,post} chỉ chạy khi THẬT SỰ có cert cần gia hạn
    # (còn dưới 30 ngày), không phải mỗi lần timer tick — thực tế ~60 ngày một lần,
    # nginx dừng chừng 15 giây.
    cat > /etc/letsencrypt/renewal-hooks/pre/app-chat-stop-nginx.sh <<HOOK
#!/bin/sh
cd "${install_dir}" && docker compose stop nginx
HOOK

    # `start nginx` cũng chính là bước nạp chứng chỉ mới: nginx đọc cert MỘT LẦN lúc
    # khởi động và mount /etc/letsencrypt là read-only, nên file mới trên host không
    # tự có hiệu lực — thiếu hook này thì gia hạn xong vẫn phục vụ cert cũ.
    cat > /etc/letsencrypt/renewal-hooks/post/app-chat-start-nginx.sh <<HOOK
#!/bin/sh
cd "${install_dir}" && docker compose start nginx
HOOK

    chmod +x /etc/letsencrypt/renewal-hooks/pre/app-chat-stop-nginx.sh \
             /etc/letsencrypt/renewal-hooks/post/app-chat-start-nginx.sh
}

# Mặc định certbot.timer chạy 2 lần/ngày với độ trễ ngẫu nhiên tới 12 tiếng, nên lần
# gia hạn thật (kèm ~15 giây nginx dừng) rơi trúng giờ làm việc là chuyện thường.
pin_certbot_timer_to_night() {
    systemctl cat certbot.timer >/dev/null 2>&1 || return 1

    mkdir -p /etc/systemd/system/certbot.timer.d
    # OnCalendar= rỗng ở dòng đầu là BẮT BUỘC: thiếu nó thì lịch mới CỘNG THÊM vào
    # lịch mặc định chứ không thay thế.
    cat > /etc/systemd/system/certbot.timer.d/app-chat-schedule.conf <<'TIMER'
[Timer]
OnCalendar=
OnCalendar=*-*-* 03:00:00
RandomizedDelaySec=1800
TIMER
    systemctl daemon-reload || true
    systemctl restart certbot.timer >/dev/null 2>&1 || true
}

install_certbot_nginx_hooks "$(pwd)"
if pin_certbot_timer_to_night; then
    echo "--> Gia hạn chứng chỉ: đã bật tự động (kiểm mỗi đêm ~03:00)."
else
    echo "--> Đã đặt hook gia hạn. Chưa thấy certbot.timer — đặt cron thay thế:"
    echo "    sudo crontab -e   →   0 3 * * * certbot renew --quiet"
fi

echo "--> Đang nạp các Docker Images offline..."
for img in images/*.tar; do
    if [ -f "$img" ]; then
        echo "Loading $img..."
        docker load -i "$img"
    fi
done

# Máy nhỏ khởi động theo hai đợt. `docker compose up -d` một phát dựng cả 9 container
# cùng lúc: JVM của backend đang xin bộ nhớ nhiều nhất đúng lúc Postgres khởi tạo
# cluster và MinIO quét volume. Đỉnh cộng dồn đó vượt trần trên máy 2GB, dù mức dùng
# ổn định sau đó thì thừa chỗ. Chờ hạ tầng healthy rồi mới dựng phần còn lại.
SERVER_RAM_MB=$(awk '/MemTotal/ {print int($2/1024)}' /proc/meminfo)
if [ "${SERVER_RAM_MB}" -lt 3000 ]; then
    echo "--> Máy nhỏ: khởi chạy theo hai đợt để không dồn đỉnh bộ nhớ."
    echo "    Đợt 1 — hạ tầng (postgres, redis, minio)..."
    docker compose up -d postgres redis minio
    echo "    Chờ hạ tầng sẵn sàng..."
    for _ in $(seq 1 30); do
        if docker compose ps --format '{{.Service}} {{.Health}}' 2>/dev/null \
             | grep -E '^(postgres|minio) ' | grep -qv healthy; then
            sleep 5
        else
            break
        fi
    done
    echo "    Đợt 2 — ứng dụng (backend, centrifugo, livekit, nginx)..."
    docker compose up -d
else
    echo "--> Khởi chạy toàn bộ hệ thống..."
    docker compose up -d
fi

echo "================================================================="
echo "  TRIỂN KHAI HOÀN TẤT! Truy cập: https://${DOMAIN}"
echo "================================================================="
if [ -n "${ADMIN_PASSWORD:-}" ]; then
    echo
    echo "  TÀI KHOẢN QUẢN TRỊ ĐẦU TIÊN"
    echo "     Tên đăng nhập : admin"
    echo "     Mật khẩu      : ${ADMIN_PASSWORD}"
    echo "     Ghi lại ngay — mật khẩu chỉ hiện MỘT LẦN ở đây (và trong ./.env)."
    echo
fi
echo "  Kiểm tra:  docker compose ps"
echo "  Log:       docker compose logs -f backend"
echo "  Mở firewall: 80/tcp 443/tcp 7881/tcp 7882/udp 3478/udp"
echo "  Metrics:   http://127.0.0.1:8081/actuator/prometheus  (cổng quản trị, chỉ nội bộ)"
if [ "${SELF_SIGNED:-0}" = "1" ]; then
    echo
    echo "  LƯU Ý: đang dùng chứng chỉ TỰ KÝ — trình duyệt sẽ báo không an toàn."
    echo "  Xin chứng chỉ thật khi domain đã trỏ về máy chủ này. Nginx đang giữ cổng 80"
    echo "  nên PHẢI dừng nó trước, không thì certbot báo 'Address already in use':"
    echo "     cd $(pwd)"
    echo "     docker compose stop nginx"
    echo "     sudo certbot certonly --standalone -d ${DOMAIN}"
    echo "     docker compose start nginx"
    echo
    echo "  Gia hạn 90 ngày/lần về sau đã TỰ ĐỘNG (hook + lịch 03:00 vừa cài đặt)."
    echo "  Kiểm tra bất cứ lúc nào:  sudo certbot certificates"
fi
EOF

chmod +x "${DEPLOY_DIR}/install.sh"

echo -e "${GREEN}==> 8. Tạo tài liệu hướng dẫn Hướng dẫn Triển khai (README_DEPLOY.md)...${NC}"
cat << EOF > "${DEPLOY_DIR}/README_DEPLOY.md"
# HƯỚNG DẪN TRIỂN KHAI HỆ THỐNG APP-CHAT ON-PREMISE

Bản cài này đã được cấu hình sẵn cho domain: **${DOMAIN}**

## Yêu cầu Máy chủ
1. HĐH: Linux (Ubuntu 20.04/22.04 LTS hoặc RHEL/CentOS 8+)
2. Đã cài đặt: **Docker** và **Docker Compose v2+**
3. RAM: tối thiểu **2 GB** (script tự thêm swap), khuyến nghị **8 GB**.
   CPU: tối thiểu **2 nhân**, khuyến nghị **4 nhân**. Đĩa: tối thiểu **25 GB** trống.
4. Domain \`${DOMAIN}\` đã trỏ về IP máy chủ này
5. Cổng mạng cần mở:
   - \`80\` (HTTP) & \`443\` (HTTPS)
   - \`7881/tcp\`, \`7882/udp\`, \`3478/udp\` (Gọi Voice/Video LiveKit)

## Cài đặt — một lệnh
\`\`\`bash
sudo ./${PACKAGE_NAME}.run
\`\`\`
File tự giải nén vào \`/opt/app-chat\` rồi chạy cài đặt: sinh \`.env\` với secret ngẫu
nhiên, nạp toàn bộ Docker image offline và khởi chạy hệ thống.

Muốn cài vào thư mục khác: \`sudo ./${PACKAGE_NAME}.run /duong/dan/khac\`
Chỉ giải nén, không cài: \`sudo ./${PACKAGE_NAME}.run /opt/app-chat --extract-only\`

## Chứng chỉ HTTPS
Nếu máy chủ chưa có chứng chỉ, script tạo tạm một chứng chỉ **tự ký** để hệ thống
chạy được ngay (trình duyệt sẽ cảnh báo). Xin chứng chỉ thật:
\`\`\`bash
cd /opt/app-chat
docker compose stop nginx
sudo certbot certonly --standalone -d ${DOMAIN}
docker compose start nginx
\`\`\`

**Phải dừng nginx trước.** Nó đang giữ cổng 80, mà \`--standalone\` cũng cần đúng cổng đó
để Let's Encrypt xác minh tên miền. Bỏ qua bước này thì certbot báo
\`Address already in use\`.

### Gia hạn — đã tự động sẵn
Chứng chỉ Let's Encrypt hết hạn sau **90 ngày**. Hết hạn là đứt cả web lẫn app
mobile/desktop — tất cả đều gọi vào nginx này, và app native không có nút "bỏ qua
cảnh báo" như trình duyệt.

\`install.sh\` đã cài sẵn hai thứ nên không phải làm gì thêm:
- hook tự dừng/bật nginx quanh lúc gia hạn (\`/etc/letsencrypt/renewal-hooks/\`),
- lịch kiểm mỗi đêm khoảng 03:00 (\`/etc/systemd/system/certbot.timer.d/\`).

Hook chỉ kích hoạt khi chứng chỉ còn dưới 30 ngày, nên thực tế khoảng 60 ngày mới có
một lần nginx dừng ~15 giây lúc rạng sáng. Cuộc gọi đang diễn ra **không** rớt — media
LiveKit đi thẳng qua \`7881/7882/3478\`, không qua nginx.

Kiểm tra bất cứ lúc nào:
\`\`\`bash
sudo certbot certificates
\`\`\`
\`\`\`bash
systemctl list-timers certbot.timer
\`\`\`

Muốn diễn tập thử thì \`sudo certbot renew --dry-run\` — lệnh này **cũng chạy hook**, nên
nginx sẽ dừng vài giây; chạy ngoài giờ làm việc.

## Kiểm tra Trạng thái

Muốn biết hệ thống có ổn không, chạy **một lệnh** — in ra đúng một màn hình, mỗi dòng
một câu hỏi (✓ ổn, ! nên để ý, ✗ phải xử lý) và kết luận ở dòng cuối:
\`\`\`bash
cd /opt/app-chat && sudo ./scripts/health-summary.sh
\`\`\`

Dòng báo dịch vụ hỏng kèm sẵn lệnh cần chạy tiếp. Sau khi chạy \`setup-backup.sh\` (mục Sao
lưu), bản này còn tự gửi qua email / webhook lúc 07:45 mỗi sáng — không thấy tin nghĩa là máy
chủ có chuyện. Khi cần xem chi tiết hơn:
\`\`\`bash
cd /opt/app-chat
docker compose ps
docker compose logs -f backend
\`\`\`

## Đăng nhập lần đầu

Script cài đặt in ra tài khoản quản trị (\`admin\`) kèm mật khẩu ngẫu nhiên ở dòng cuối.
Mật khẩu cũng nằm trong \`.env\` (\`APP_ADMIN_PASSWORD\`). Đăng nhập bằng tài khoản này rồi
vào **Quản lý nhân viên** để tạo tài khoản cho từng người.

## Tài nguyên máy chủ

Mỗi container có hạn mức RAM và CPU riêng, ghi trong \`.env\` (khối \`MEM_*\` và \`CPU_*\`).
Không có hạn mức thì một dịch vụ phình to sẽ kéo cả hệ thống xuống, và tiến trình bị
hệ điều hành giết thường không phải thủ phạm.

Script cài đặt tự chọn ngân sách theo RAM và số nhân CPU của máy chủ. Xem đang áp cấu
hình nào:
\`\`\`bash
grep RESOURCE_PROFILE .env
\`\`\`

Nếu thấy \`RESOURCE_PROFILE_LOCKED=1\` thì ngân sách đã được chốt sẵn lúc đóng gói theo
cấu hình máy dự kiến, và \`install.sh\` **không tự dò máy thật**. Chốt nhỏ hơn máy thật là
hợp lệ khi bạn cố ý chỉ chia cho app-chat một phần máy. Nhưng nếu máy thật lớn hơn nhiều
và bạn muốn dùng hết, cài lại với:
\`\`\`bash
RECOMPUTE_RESOURCES=1 ./install.sh
\`\`\`

Cờ này tính lại **toàn bộ** ngân sách theo máy thật. Nên dùng nó thay vì sửa tay từng
biến, vì các nhóm phải khớp nhau: nâng \`MEM_POSTGRES\` mà quên \`PG_SHARED_BUFFERS\` thì
không nhanh hơn, nâng trần upload mà quên \`MEM_BACKEND\` thì OOM.

Muốn chỉnh lẻ: sửa trực tiếp \`.env\` rồi \`docker compose up -d\`. Lưu ý **đặt quá thấp còn
tệ hơn không đặt** — container chạm trần sẽ bị dừng và khởi động lại liên tục. Đo mức
dùng thật trước khi siết:
\`\`\`bash
docker stats --no-stream
\`\`\`

### Chẩn đoán khi có sự cố

Bản cài này không kèm Prometheus/Grafana — chúng tốn 832 MB RAM cho thứ không tham gia
vào việc phục vụ người dùng. Ba công cụ dưới đây đủ cho hầu hết tình huống:

\`\`\`bash
docker stats --no-stream          # RAM/CPU thực tế từng container
docker compose logs -f backend    # log ứng dụng
curl -s http://127.0.0.1:8081/actuator/health   # backend còn phục vụ được không
\`\`\`

### Máy chủ dưới 3GB RAM

Bộ cài áp hồ sơ \`2GB\`: trần upload hạ xuống 25 MB, pool DB 8 kết nối, heap JVM ~450 MB.
Kèm theo hai điều kiện script tự lo nhưng cần biết:

- **Swap 2 GB tại \`/swapfile\`** được tạo và bật (\`vm.swappiness=10\`). Đây là lưới an
  toàn cho các đợt xin bộ nhớ ngắn của JVM và Postgres — **đừng tắt**. Tự lo swap theo
  cách khác thì cài với \`SKIP_SWAP_SETUP=1\`.
- **Khởi động chia hai đợt** (hạ tầng trước, ứng dụng sau) để không dồn đỉnh bộ nhớ.
  Khi tự khởi động lại sau này, dùng lại thứ tự đó nếu thấy container bị OOM-kill:
  \`\`\`bash
  docker compose up -d postgres redis minio && sleep 30 && docker compose up -d
  \`\`\`

Kiểm tra có container nào từng bị hệ điều hành giết:
\`\`\`bash
docker inspect app_chat_backend_prod --format '{{.State.OOMKilled}} {{.RestartCount}}'
\`\`\`

## Theo dõi dung lượng đĩa

Kho tệp đính kèm là khoản lớn nhất và chỉ tăng. Với khoảng 200 người dùng, ước tính
12 GB mỗi tháng.

**Đặt cảnh báo tự động thay vì tự nhớ đi xem** — đĩa đầy làm Postgres ngừng ghi (và có
thể không khởi động lại được), nên biết ở mức 70% quan trọng hơn biết ở mức 100%:
\`\`\`bash
sudo crontab -e
\`\`\`
\`\`\`
0 7 * * * cd /opt/app-chat && ./scripts/check-disk-space.sh
\`\`\`

Script im lặng khi bình thường, chỉ lên tiếng khi vượt **70%** (cảnh báo) hoặc **85%**
(nguy cấp) — kèm sẵn hướng xử lý. Cron gửi phần in ra qua mail hệ thống; máy không có
mail thì đặt \`DISK_ALERT_WEBHOOK\` trong \`.env\` (Slack / Google Chat / Discord).
Ngưỡng đổi bằng \`DISK_WARN_PERCENT\` / \`DISK_CRIT_PERCENT\`. Xem ngay tại chỗ:
\`\`\`bash
./scripts/check-disk-space.sh -v
\`\`\`

Khi đĩa vượt 70%, ba cách giảm tốc (sửa \`.env\` rồi \`docker compose up -d\`):

| Biến | Mặc định | Hạ xuống |
|---|---|---|
| \`APP_STORAGE_MAX_VIDEO_MB\` | 100 | 50 |
| \`APP_STORAGE_MAX_FILE_MB\` | 200 | 100 |
| \`APP_MY_DOCUMENTS_QUOTA_MB\` | 5120 | 100 |

> \`APP_MY_DOCUMENTS_QUOTA_MB\` là trần **mỗi người dùng**: nhu cầu đĩa bằng trần × số
> người (5120MB × 200 người ≈ 1TB). Đây là van hiệu quả nhất khi đĩa gần đầy.

## Cảnh báo khi dịch vụ sập

\`setup-backup.sh\` (mục Sao lưu bên dưới) đặt sẵn một cron chạy **mỗi phút**: thử backend
qua cổng quản trị, thử đúng con đường người dùng đi qua nginx, và xem có container nào vừa
tự khởi động lại. Một đợt hỏng tích đủ 3 lần hỏng thì gửi cảnh báo qua email / webhook;
đợt chỉ khép khi đã ổn 5 phút liền, nên dịch vụ chập chờn vẫn bị báo. Nhắc lại mỗi 30 phút
chừng nào còn hỏng, và báo khi đã khôi phục. Nhật ký sự cố nằm ở
\`/var/log/chat-uptime.log\`. Xem ngay tại chỗ:
\`\`\`bash
sudo ./scripts/check-uptime.sh -v
\`\`\`

> Cron này chạy trên chính máy chủ nó canh: máy mất nguồn hay mất mạng thì không còn ai
> gửi cảnh báo. Phủ trường hợp đó bằng hai dịch vụ miễn phí bên ngoài: UptimeRobot (loại
> **Keyword**, từ khoá \`"status":"UP"\`, báo khi từ khoá không xuất hiện) gọi vào
> \`https://<tên-miền>/api/health\`; và một check healthchecks.io (chu kỳ 1 phút, ân hạn
> 5 phút) có địa chỉ ping điền vào \`UPTIME_HEARTBEAT_URL\` trong \`.env\` — máy chết hay
> cron ngừng thì nó báo.

## Bản quyền (license.key)

- File \`license.key\` được cấp riêng cho từng khách hàng, có **thời hạn sử dụng**.
  Bản dùng thử mặc định là **30 ngày** kể từ ngày cấp.
- File được mount read-only vào container backend. Xem hạn dùng và trạng thái:
  \`\`\`bash
  docker compose logs backend | grep -i license
  \`\`\`
- Còn **7 ngày** trước hạn, ứng dụng hiện dải cảnh báo vàng cho người dùng.
- Quá hạn vẫn còn **7 ngày ân hạn**: hệ thống chạy đầy đủ, banner đỏ đếm ngược ngày dừng.
- **Hết ân hạn thì mọi chức năng bị khoá**: máy chủ vẫn chạy nhưng mọi yêu cầu trả về
  lỗi bản quyền và ứng dụng hiện thông báo chặn toàn màn hình. Liên hệ nhà cung cấp lấy
  file \`license.key\` mới, ghi đè file cũ rồi chạy:
  \`\`\`bash
  docker compose restart backend
  \`\`\`
- Không sửa nội dung \`license.key\`: file có chữ ký số, mọi thay đổi đều bị từ chối.
- Đổi giờ hệ thống lùi về quá khứ cũng khiến hệ thống bị khoá (chống gian lận hạn dùng).

## Sao lưu
Dữ liệu nằm trong Docker volume (\`pg_prod_data\`, \`minio_prod_data\`). Redis không có
volume — nó chỉ giữ dữ liệu tạm, tái tạo được từ Postgres.
**Không bao giờ chạy \`docker compose down -v\`** — cờ \`-v\` xoá sạch dữ liệu.

Bật sao lưu tự động bằng **một lệnh, chạy một lần**:

\`\`\`bash
cd /opt/app-chat && sudo ./scripts/setup-backup.sh
\`\`\`

Lệnh này tự cài \`rsync\` và \`age\`, dò tên container, điền cấu hình vào \`.env\`, đặt lịch
chạy hằng đêm, sao lưu thử một lần rồi diễn tập khôi phục để chứng minh bản vừa tạo dùng
được. Chạy lại lúc nào cũng an toàn.

**Bản sao lưu được mã hoá.** Lần đầu, lệnh trên dừng lại để tạo **khoá sao lưu**: người giữ
khoá đặt mật khẩu rồi chép file \`backup-key-<key-id>.age\` ra **ít nhất hai nơi ngoài máy
chủ**. Mất file hoặc mật khẩu thì không ai mở được bản sao lưu. Khôi phục/diễn tập đầy đủ:
\`sudo ./scripts/restore-prod.sh --key <file khoá>\`. Kiểm tra mọi lớp bảo vệ:
\`sudo ./scripts/check-protection.sh\`.

Nên khai báo luôn nơi cất bản sao ở máy khác và nơi nhận cảnh báo (đĩa đầy, Postgres
xuống sức, dịch vụ sập):

\`\`\`bash
sudo ./scripts/setup-backup.sh --retention 3 --rsync-dest user@may-khac:/duong/dan/ --webhook https://...
\`\`\`

> ⚠️ Chưa khai báo \`--rsync-dest\` thì backup nằm **cùng ổ đĩa** với dữ liệu gốc — hỏng
> ổ là mất cả hai.

### Nhận cảnh báo qua email

Mọi cảnh báo (dịch vụ sập, đĩa đầy, Postgres xuống sức) và bản tóm tắt mỗi sáng đi chung
một bộ kênh. Muốn nhận qua email, điền bốn dòng trong \`.env\`:

\`\`\`
ALERT_EMAIL_TO=quantri@congty.vn,kythuat@congty.vn
ALERT_SMTP_URL=smtps://smtp.gmail.com:465
ALERT_SMTP_USER=canhbao@gmail.com
ALERT_SMTP_PASSWORD=<mật khẩu ứng dụng>
\`\`\`

Với Gmail, \`ALERT_SMTP_PASSWORD\` là **mật khẩu ứng dụng** (16 ký tự viết liền, tạo tại
myaccount.google.com/apppasswords sau khi bật xác minh 2 bước), không phải mật khẩu đăng
nhập. Điền xong gửi thử ngay — đừng đợi tới lúc có sự cố mới biết cấu hình sai:

\`\`\`bash
./scripts/send-alert.sh "Thử cảnh báo"
\`\`\`

Muốn mỗi lần sao lưu gói thêm **một file mang đi được**, thêm cờ \`--bundle\`. Khi đó
trong \`backups/\` sẽ có \`full_<thời-điểm>.tar\` — chép file đó đi đâu cũng khôi phục
được, kể cả sang máy mới hoàn toàn.

## Khôi phục
Một script lo cả việc kiểm tra lẫn khôi phục thật:

\`\`\`bash
sudo ./scripts/restore-prod.sh --list   # xem có những bản nào
sudo ./scripts/restore-prod.sh          # KIỂM TRA bản mới nhất (an toàn)
\`\`\`

Chạy không cờ là **diễn tập**: nạp vào database và bucket tạm, đối chiếu số liệu với
bản đang chạy rồi tự dọn — không chạm dữ liệu thật. Kết luận in ra là \`DÙNG ĐƯỢC\`
hoặc \`CÓ VẤN ĐỀ\`. Lịch tự động đã đặt sẵn mùng 1 hằng tháng.

Khi có sự cố thật, chỉ vào bản muốn khôi phục và thêm \`--apply\`:

\`\`\`bash
sudo ./scripts/restore-prod.sh backups/full_20260823-020000.tar --apply
\`\`\`

Script hỏi xác nhận, tự chụp một bản an toàn của dữ liệu hiện tại trước khi ghi đè, dừng
backend trong lúc khôi phục rồi bật lại.

**Dựng lại trên máy mới hoàn toàn** (mất cả máy chủ cũ): cài Docker, bung bộ cài, chép
file \`full_*.tar\` sang rồi chạy — script tự đọc cấu hình từ trong chính file backup,
không cần \`.env\` có sẵn:

\`\`\`bash
sudo ./scripts/restore-prod.sh /duong/dan/full_20260823-020000.tar --apply --with-config
\`\`\`
EOF

echo -e "${GREEN}==> 9. Gộp thành MỘT file tự cài (.run)...${NC}"
PAYLOAD="${DIST_DIR}/.payload.tar.gz"
tar -czf "${PAYLOAD}" -C "${DEPLOY_DIR}" .

cat << 'HEADER_EOF' > "${DIST_DIR}/.header.sh"
#!/usr/bin/env bash
# Bộ cài app-chat on-premise — file tự giải nén.
#   sudo ./<file>.run [thư-mục-đích] [--extract-only]
set -e

TARGET_DIR="/opt/app-chat"
EXTRACT_ONLY=0
for arg in "$@"; do
    case "$arg" in
        --extract-only) EXTRACT_ONLY=1 ;;
        *) TARGET_DIR="$arg" ;;
    esac
done

PAYLOAD_LINE=$(awk '/^__PAYLOAD_BELOW__$/ { print NR + 1; exit 0; }' "$0")

echo "==> Giải nén bộ cài vào ${TARGET_DIR}..."
mkdir -p "${TARGET_DIR}"

# Bộ cài LUÔN mang theo firebase-service-account.json — file rỗng `{}` nếu máy build
# không có credential thật — và tar ghi đè không hỏi. Đè lên credential đang chạy thì
# push notification chết IM LẶNG: backend vẫn khởi động bình thường, chỉ rơi về Mock
# Mode và ghi log [MOCK PUSH]. Giữ lại file thật nếu máy đích đang có.
FIREBASE_FILE="${TARGET_DIR}/firebase-service-account.json"
KEPT_FIREBASE=""
if [ -f "${FIREBASE_FILE}" ] && grep -q '"private_key"' "${FIREBASE_FILE}" 2>/dev/null; then
    KEPT_FIREBASE="$(mktemp)"
    cp "${FIREBASE_FILE}" "${KEPT_FIREBASE}"
fi

tail -n +"${PAYLOAD_LINE}" "$0" | tar -xzf - -C "${TARGET_DIR}"

if [ -n "${KEPT_FIREBASE}" ]; then
    if ! grep -q '"private_key"' "${FIREBASE_FILE}" 2>/dev/null; then
        cp "${KEPT_FIREBASE}" "${FIREBASE_FILE}"
        echo "==> Giữ lại firebase-service-account.json đang dùng (bộ cài mang file rỗng)."
    fi
    rm -f "${KEPT_FIREBASE}"
fi

if [ "${EXTRACT_ONLY}" = "1" ]; then
    echo "==> Đã giải nén xong. Chạy cài đặt: cd ${TARGET_DIR} && ./install.sh"
    exit 0
fi

cd "${TARGET_DIR}"
exec ./install.sh
HEADER_EOF

echo "__PAYLOAD_BELOW__" >> "${DIST_DIR}/.header.sh"
cat "${DIST_DIR}/.header.sh" "${PAYLOAD}" > "${RUN_FILE}"
chmod +x "${RUN_FILE}"
rm -f "${PAYLOAD}" "${DIST_DIR}/.header.sh"

RUN_SIZE="$(du -h "${RUN_FILE}" | cut -f1)"

echo -e "${BLUE}======================================================================${NC}"
echo -e "${GREEN} ĐÓNG GÓI HOÀN TẤT${NC}"
echo -e "${GREEN}   File giao khách : ${RUN_FILE} (${RUN_SIZE})${NC}"
echo -e "${GREEN}   Domain          : ${DOMAIN}${NC}"
echo -e "${GREEN}   Cài trên máy chủ: sudo ./$(basename "${RUN_FILE}")${NC}"
echo -e "${BLUE}======================================================================${NC}"
