#!/usr/bin/env bash

set -e

# Chạy thử stack PRODUCTION ngay trên máy dev, trước khi đóng gói giao khách.
#
#   ./scripts/local-test-onprem.sh          # dựng và khởi chạy
#   ./scripts/local-test-onprem.sh --down   # dọn sạch (xoá cả dữ liệu thử)
#
# Không đụng tới stack dev đang chạy: project riêng, chỉ mở cổng 80.

GREEN='\033[0;32m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${PROJECT_ROOT}"

PROJECT_NAME="app-chat-localtest"
ENV_FILE=".env.local-test"
COMPOSE=(docker compose -p "${PROJECT_NAME}"
         -f docker-compose.prod.yml -f docker-compose.local-test.yml
         --env-file "${ENV_FILE}")

if [ "${1:-}" = "--down" ]; then
    echo -e "${BLUE}Dọn stack thử nghiệm (gồm cả volume dữ liệu)...${NC}"
    "${COMPOSE[@]}" down -v
    echo -e "${GREEN}Đã dọn xong. File ${ENV_FILE} vẫn giữ để lần sau chạy lại.${NC}"
    exit 0
fi

docker info >/dev/null 2>&1 || { echo -e "${RED}Docker chưa chạy. Mở Docker Desktop rồi thử lại.${NC}"; exit 1; }

echo -e "${BLUE}======================================================================${NC}"
echo -e "${BLUE}  THỬ STACK PRODUCTION TRÊN MÁY DEV — http://localhost${NC}"
echo -e "${BLUE}======================================================================${NC}"

# --- 1. Secret cho phiên thử -----------------------------------------------------
# SecretsGuard (profile prod) từ chối khởi động nếu còn placeholder, nên bản thử cũng
# phải có secret thật — đây là một phần của thứ cần kiểm chứng.
if [ ! -f "${ENV_FILE}" ]; then
    echo -e "${GREEN}==> 1. Tạo ${ENV_FILE} với secret ngẫu nhiên...${NC}"
    cp .env.prod.example "${ENV_FILE}"

    set_env_var() {
        local key="$1" value="$2"
        if grep -q "^${key}=" "${ENV_FILE}"; then
            sed -i.bak "s|^${key}=.*|${key}=${value}|" "${ENV_FILE}"
        else
            echo "${key}=${value}" >> "${ENV_FILE}"
        fi
        rm -f "${ENV_FILE}.bak"
    }

    for var in APP_JWT_SECRET CENTRIFUGO_API_KEY CENTRIFUGO_HMAC_SECRET \
               POSTGRES_PASSWORD REDIS_PASSWORD MINIO_ROOT_PASSWORD \
               LIVEKIT_API_SECRET CENTRIFUGO_ADMIN_PASSWORD CENTRIFUGO_ADMIN_SECRET \
               APP_AUTH_REGISTRATION_SECRET; do
        set_env_var "${var}" "$(openssl rand -hex 32)"
    done

    set_env_var "APP_ADMIN_PASSWORD" "localtest123456"
    set_env_var "APP_CORS_ALLOWED_ORIGINS" "http://localhost"
    set_env_var "CENTRIFUGO_WS_URL" "ws://localhost/connection/websocket"
    set_env_var "LIVEKIT_WS_URL" "ws://localhost/livekit"
    set_env_var "APP_STORAGE_PUBLIC_BASE_URL" "http://localhost/chat-attachments"
    set_env_var "APP_AVATAR_PUBLIC_BASE_URL" "http://localhost/avatars"
    chmod 600 "${ENV_FILE}"
else
    echo -e "${GREEN}==> 1. Dùng lại ${ENV_FILE} có sẵn.${NC}"
fi

# --- 2. Hai file backend bắt buộc phải mount được -------------------------------
if [ ! -f "license.key" ]; then
    echo -e "${YELLOW} - Chưa có license.key, sinh bản thử 30 ngày...${NC}"
    python3 scripts/generate_license.py --customer "LocalTest" --days 30
fi
[ -f "firebase-service-account.json" ] || echo '{}' > firebase-service-account.json

# --- 3. Frontend trỏ http://localhost --------------------------------------------
echo -e "${GREEN}==> 2. Build web (trỏ http://localhost)...${NC}"
(
    cd chat_frontend
    flutter build web --release \
        --dart-define=API_BASE_URL=http://localhost \
        --dart-define=CENTRIFUGO_WS_URL=ws://localhost/connection/websocket
)
rm -rf frontend-dist/* && mkdir -p frontend-dist
cp -r chat_frontend/build/web/* frontend-dist/

# --- 4. Image backend -------------------------------------------------------------
echo -e "${GREEN}==> 3. Build image backend (lần đầu mất vài phút)...${NC}"
docker build -t app-chat-backend:latest ./chat-backend
docker build -t app-chat-sticker-seed:latest -f ./scripts/seed-stickers.Dockerfile ./scripts

# --- 5. Khởi chạy -----------------------------------------------------------------
echo -e "${GREEN}==> 4. Khởi chạy stack...${NC}"
"${COMPOSE[@]}" up -d

echo -e "${BLUE}======================================================================${NC}"
echo -e "${GREEN} ĐANG CHẠY — mở http://localhost${NC}"
echo -e "${GREEN}   Đăng nhập : admin / localtest123456${NC}"
echo ""
echo -e "   Trạng thái : ${COMPOSE[*]} ps"
echo -e "   Log backend: ${COMPOSE[*]} logs -f backend"
echo -e "   Dọn sạch   : ./scripts/local-test-onprem.sh --down"
echo ""
echo -e "${YELLOW}   Gọi video KHÔNG dùng được ở chế độ này: media UDP của LiveKit không đi${NC}"
echo -e "${YELLOW}   qua nginx, và cổng 7881/7882 đang do stack dev giữ.${NC}"
echo -e "${BLUE}======================================================================${NC}"
